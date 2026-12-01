module Leases
  # Creates a lease with the lowest free address in the pool (or a requested
  # one), under a transaction-scoped Postgres advisory lock so two requests
  # can never pick the same address. The unique indexes on ipv4_address and
  # mac_address are the backstop.
  #
  # An address is free when no lease holds it. When none is free, the lease
  # that expired longest ago, if it is past LEASE_REUSE_GRACE_DAYS, is deleted
  # and its address reused.
  class Allocator
    class Error < StandardError
      def code = 'conflict'
    end

    class PoolExhausted < Error
      def code = 'pool_exhausted'
    end

    class AddressUnavailable < Error
      def code = 'address_unavailable'
    end

    class QuotaExceeded < Error
      def code = 'quota_exceeded'
    end

    LOCK_KEY = 0x6d76_6c61_6e # "mvlan"

    def self.call(...) = new(...).call

    # attributes: name, hostname, note, request_id, api_key.
    # requested_address: an admin-chosen IPv4 address, or nil for the next free one.
    # months: lifetime, defaulting to LEASE_DEFAULT_MONTHS.
    # enforce_quota: false for admins, who are not limited by LEASE_MAX_PER_USER.
    def initialize(owner:, attributes: {}, requested_address: nil, months: nil, enforce_quota: true,
                   config: AppConfig.current)
      @owner = owner
      @attributes = attributes
      @requested_address = requested_address.presence
      @months = months || config.lease_default_months
      @enforce_quota = enforce_quota
      @config = config
    end

    def call
      Lease.transaction do
        Lease.connection.execute("SELECT pg_advisory_xact_lock(#{LOCK_KEY})")
        check_quota!
        index = @requested_address ? requested_index : free_index
        build(index).tap(&:save!)
      end
    end

    private

    def pool = @config.pool

    def check_quota!
      return unless @enforce_quota
      return if @owner.leases.live.count < @config.lease_max_per_user

      raise QuotaExceeded, "#{@owner.display_name} already has #{@config.lease_max_per_user} leases, the most allowed"
    end

    def build(index)
      Lease.new(@attributes.merge(user: @owner, ipv4_address: pool.address_for(index).to_s,
                                  mac_address: pool.mac_for(index).to_s,
                                  expires_at: Lease.default_expiry(@months)))
    end

    def requested_index
      unless pool.allocatable?(@requested_address)
        raise AddressUnavailable, "#{@requested_address} is not an address in the pool (#{pool.cidr}, " \
                                  "#{pool.range_start}-#{pool.range_end}, gateway excluded)"
      end

      index = pool.index_of(@requested_address)
      holder = holder_of(index)
      return index if holder.nil?
      return reclaim(holder, index) if reclaimable?(holder)

      raise AddressUnavailable, "#{@requested_address} is already leased"
    end

    def free_index
      free = first_untaken_index
      return free if free

      oldest = Lease.reclaimable.find { |lease| pool.allocatable?(lease.ipv4) }
      raise PoolExhausted, "no free addresses in #{pool.cidr}" unless oldest

      reclaim(oldest, pool.index_of(oldest.ipv4))
    end

    def first_untaken_index
      taken_addresses, taken_macs = taken
      pool.each_index.find do |index|
        taken_addresses.exclude?(pool.address_for(index).to_s) && taken_macs.exclude?(pool.mac_for(index).to_s)
      end
    end

    def taken
      rows = Lease.pluck(:ipv4_address, :mac_address)
      [rows.to_set { |ip, _| ip.to_s }, rows.to_set { |_, mac| mac.to_s }]
    end

    # Whatever lease holds the index's address or its MAC.
    def holder_of(index)
      Lease.find_by(ipv4_address: pool.address_for(index).to_s) ||
        Lease.find_by(mac_address: pool.mac_for(index).to_s)
    end

    def reclaimable?(lease) = Lease.reclaimable.exists?(lease.id)

    def reclaim(lease, index)
      Rails.logger.info("Reclaiming lease #{lease.id} (#{lease.ipv4}), expired #{lease.expires_at.iso8601}")
      lease.destroy!
      index
    end
  end
end

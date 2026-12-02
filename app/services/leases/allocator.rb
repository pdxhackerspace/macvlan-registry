module Leases
  # Hands out addresses, under a transaction-scoped Postgres advisory lock so
  # two requests can never pick the same address. The unique indexes on
  # ipv4_address and mac_address are the backstop.
  #
  # `call` creates a lease with the lowest free address in the pool (or a
  # requested one); `reassign` moves an existing lease to another address or
  # MAC. A lease's MAC is the one that goes with its address (base MAC plus
  # the address's index) unless a MAC is asked for.
  #
  # An address is free when no lease holds it. When none is free, the lease
  # that expired longest ago, if it is past LEASE_REUSE_GRACE_DAYS, is deleted
  # and its address reused. The same goes for a requested address or MAC.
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

    class InvalidAddress < Error
      def code = 'invalid_address'
    end

    class QuotaExceeded < Error
      def code = 'quota_exceeded'
    end

    LOCK_KEY = 0x6d76_6c61_6e # "mvlan"

    # requested_mac for `reassign`: the MAC that goes with the lease's address.
    DEFAULT_MAC = :default

    def self.call(...) = new(...).call

    # Moves a lease to another address and/or MAC, and saves `attributes` with it.
    # ipv4_address: a pool address, or nil to keep the current one.
    # mac_address: a MAC; DEFAULT_MAC for the one that goes with the (new) address;
    #   nil to keep the current one, unless it is the default, which follows the address.
    def self.reassign(lease, ipv4_address: nil, mac_address: nil, attributes: {}, config: AppConfig.current)
      new(owner: lease.user, attributes: attributes, requested_address: ipv4_address, requested_mac: mac_address,
          config: config).reassign(lease)
    end

    # The address and MAC the next `call` would most likely give, for showing
    # in a form. It takes no lock, so it is only a guess; nil when none is free.
    def self.preview(config: AppConfig.current)
      allocator = new(owner: nil, config: config)
      index = allocator.send(:first_untaken_index)
      index && { ipv4_address: config.pool.address_for(index).to_s, mac_address: config.pool.mac_for(index).to_s }
    end

    # attributes: name, hostname, note, request_id, api_key.
    # requested_address: an admin-chosen IPv4 address, or nil for the next free one.
    # requested_mac: a MAC address, or nil for the one that goes with the address.
    # months: lifetime, defaulting to LEASE_DEFAULT_MONTHS.
    # enforce_quota: false for admins, who are not limited by LEASE_MAX_PER_USER.
    def initialize(owner:, attributes: {}, requested_address: nil, requested_mac: nil, months: nil,
                   enforce_quota: true, config: AppConfig.current)
      @owner = owner
      @attributes = attributes
      @requested_address = requested_address.presence&.to_s&.strip
      @requested_mac = normalize_mac(requested_mac)
      @months = months || config.lease_default_months
      @enforce_quota = enforce_quota
      @config = config
    end

    def call
      locked do
        check_quota!
        index = @requested_address ? requested_index : free_index
        mac = custom_mac || pool.mac_for(index).to_s
        claim!(:mac_address, mac)
        Lease.new(@attributes.merge(user: @owner, ipv4_address: pool.address_for(index).to_s, mac_address: mac,
                                    expires_at: Lease.default_expiry(@months))).tap(&:save!)
      end
    end

    def reassign(lease)
      locked do
        old_index = pool.index_of(lease.ipv4)
        moving = @requested_address.present? && @requested_address != lease.ipv4
        index = moving ? requested_index(except: lease) : old_index
        mac = reassigned_mac(lease, old_index, index)
        claim!(:mac_address, mac, except: lease) unless mac == lease.mac
        lease.update!(@attributes.merge(ipv4_address: moving ? pool.address_for(index).to_s : lease.ipv4,
                                        mac_address: mac))
        lease
      end
    end

    private

    def pool = @config.pool

    def locked(&)
      Lease.transaction do
        Lease.connection.execute("SELECT pg_advisory_xact_lock(#{LOCK_KEY})")
        yield
      end
    end

    def custom_mac = @requested_mac.is_a?(String) ? @requested_mac : nil

    def normalize_mac(value)
      return DEFAULT_MAC if value == DEFAULT_MAC
      return nil if value.blank?

      MacAddress.parse(value).to_s
    rescue AddressPool::Error => e
      raise InvalidAddress, e.message
    end

    # A requested MAC wins; otherwise the default for the new address when asked
    # for, or when the lease had the default for its old one. A lease outside
    # the pool as configured now has no default, so it keeps its MAC.
    def reassigned_mac(lease, old_index, index)
      return custom_mac if custom_mac

      follow = @requested_mac == DEFAULT_MAC || (old_index && lease.mac == pool.mac_for(old_index).to_s)
      follow && index ? pool.mac_for(index).to_s : lease.mac
    end

    def check_quota!
      return unless @enforce_quota
      return if @owner.leases.live.count < @config.lease_max_per_user

      raise QuotaExceeded, "#{@owner.display_name} already has #{@config.lease_max_per_user} leases, the most allowed"
    end

    def requested_index(except: nil)
      unless pool.allocatable?(@requested_address)
        raise AddressUnavailable, "#{@requested_address} is not an address in the pool (#{pool.cidr}, " \
                                  "#{pool.range_start}-#{pool.range_end}, gateway excluded)"
      end

      index = pool.index_of(@requested_address)
      claim!(:ipv4_address, pool.address_for(index).to_s, except: except)
      index
    end

    def free_index
      free = first_untaken_index
      return free if free

      oldest = Lease.reclaimable.find { |lease| pool.allocatable?(lease.ipv4) }
      raise PoolExhausted, "no free addresses in #{pool.cidr}" unless oldest

      reclaim(oldest)
      pool.index_of(oldest.ipv4)
    end

    # With a chosen MAC, only the address has to be free; otherwise its MAC too.
    def first_untaken_index
      taken_addresses, taken_macs = taken
      pool.each_index.find do |index|
        taken_addresses.exclude?(pool.address_for(index).to_s) &&
          (custom_mac || taken_macs.exclude?(pool.mac_for(index).to_s))
      end
    end

    def taken
      rows = Lease.pluck(:ipv4_address, :mac_address)
      [rows.to_set { |ip, _| ip.to_s }, rows.to_set { |_, mac| mac.to_s }]
    end

    # Frees a value another lease holds if that lease is past its grace period;
    # refuses otherwise.
    def claim!(column, value, except: nil)
      holder = Lease.where.not(id: except&.id).find_by(column => value)
      return if holder.nil?
      return reclaim(holder) if Lease.reclaimable.exists?(holder.id)

      raise AddressUnavailable, "#{value} is already leased"
    end

    def reclaim(lease)
      Rails.logger.info("Reclaiming lease #{lease.id} (#{lease.ipv4}), expired #{lease.expires_at.iso8601}")
      lease.destroy!
    end
  end
end

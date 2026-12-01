module Leases
  # How full the pool is.
  class Usage
    def initialize(pool)
      @pool = pool
    end

    delegate :size, to: :@pool
    def active = Lease.active.count
    def paused = Lease.paused.count
    def expired = Lease.expired.count
    def reclaimable = Lease.reclaimable.count

    # Addresses no lease holds, plus expired leases past the grace period.
    def free
      held = Lease.pluck(:ipv4_address).count { |ip| @pool.allocatable?(ip.to_s) }
      size - held + reclaimable
    end

    def outside_pool = Lease.includes(:user).reject(&:in_pool?)

    def to_h
      { size: size, free: free, active: active, paused: paused, expired: expired, reclaimable: reclaimable,
        outside_pool: outside_pool.size }
    end
  end
end

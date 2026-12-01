# One IPv4 address and the MAC address that goes with it, reserved for one
# owner until `expires_at`.
#
# State is derived, never stored: `expired` once expires_at has passed (pausing
# does not stop the clock), otherwise `paused` if paused_at is set, otherwise
# `active`. An expired lease keeps its address for LEASE_REUSE_GRACE_DAYS so a
# container still using it does not collide with a new one; after that the
# allocator may reclaim it. New leases come from Leases::Allocator.
class Lease < ApplicationRecord
  STATES = %w[active paused expired].freeze

  belongs_to :user
  belongs_to :api_key, optional: true

  normalizes :name, :hostname, :note, with: ->(value) { value.strip.presence }

  validates :name, presence: true, length: { maximum: 100 }
  validates :hostname, length: { maximum: 253 },
                       format: { with: /\A[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*\z/i },
                       allow_nil: true
  validates :note, length: { maximum: 2000 }
  validates :ipv4_address, :mac_address, :expires_at, presence: true
  validates :ipv4_address, :mac_address, uniqueness: true
  validates :request_id, uniqueness: true, length: { maximum: 100 }, allow_nil: true

  scope :expired, -> { where(expires_at: ..Time.current) }
  scope :unexpired, -> { where('leases.expires_at > ?', Time.current) }
  scope :live, -> { unexpired }
  scope :paused, -> { unexpired.where.not(paused_at: nil) }
  scope :active, -> { unexpired.where(paused_at: nil) }
  scope :reclaimable, lambda {
    where(expires_at: ..AppConfig.current.lease_reuse_grace_days.days.ago).order(:expires_at)
  }
  scope :in_state, lambda { |state|
    STATES.include?(state.to_s) ? public_send(state) : all
  }
  scope :ordered, -> { order(:ipv4_address) }

  def self.default_expiry(months = AppConfig.current.lease_default_months) = months.months.from_now

  def state
    return 'expired' if expired?

    paused? ? 'paused' : 'active'
  end

  def expired? = expires_at <= Time.current
  def paused? = paused_at.present?

  # Whether the address is inside the pool as it is configured now. A lease
  # made before MACVLAN_* settings changed may not be.
  def in_pool? = AppConfig.current.pool.allocatable?(ipv4_address.to_s)

  def pause!
    update!(paused_at: Time.current) unless paused?
  end

  def resume!
    update!(paused_at: nil) if paused?
  end

  def renew!(months = AppConfig.current.lease_default_months)
    update!(expires_at: self.class.default_expiry(months))
  end

  def expire!
    update!(expires_at: Time.current) unless expired?
  end

  def ipv4 = ipv4_address.to_s
  def mac = mac_address.to_s
end

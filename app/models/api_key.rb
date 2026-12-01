require 'digest'

# A bearer token for the API. It acts as its owner, with its owner's role and
# no more; a read-only key may only make GET requests. Only a SHA-256 digest of
# the token is stored: the token itself is returned once, when it is created.
class ApiKey < ApplicationRecord
  TOKEN_PREFIX = 'mvr_'.freeze
  LAST_USED_RESOLUTION = 1.minute

  belongs_to :user

  attr_reader :token

  validates :name, presence: true, length: { maximum: 100 }
  validate :expiry_in_future, on: :create

  before_validation :generate_token, on: :create

  scope :usable, -> { where(revoked_at: nil).where('expires_at IS NULL OR expires_at > ?', Time.current) }
  scope :ordered, -> { order(created_at: :desc) }

  def self.digest(token) = Digest::SHA256.hexdigest(token.to_s)

  # The key for a presented token, or nil. Looks up by digest, so the token is
  # never compared byte by byte.
  def self.authenticate(token)
    return nil unless token.to_s.start_with?(TOKEN_PREFIX)

    key = usable.includes(:user).find_by(token_digest: digest(token))
    key&.touch_last_used
    key
  end

  def revoked? = revoked_at.present?
  def expired? = expires_at.present? && expires_at <= Time.current
  def usable? = !revoked? && !expired?

  def state
    return 'revoked' if revoked?
    return 'expired' if expired?

    'active'
  end

  def revoke!
    update!(revoked_at: Time.current) unless revoked?
  end

  def touch_last_used
    return if last_used_at && last_used_at > LAST_USED_RESOLUTION.ago

    # A usage stamp, not a change to the key: no validations or updated_at.
    update_column(:last_used_at, Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  private

  def generate_token
    @token = "#{TOKEN_PREFIX}#{SecureRandom.base58(40)}"
    self.token_digest = self.class.digest(@token)
    self.token_prefix = @token[0, TOKEN_PREFIX.length + 6]
  end

  def expiry_in_future
    errors.add(:expires_at, 'must be in the future') if expires_at.present? && expires_at <= Time.current
  end
end

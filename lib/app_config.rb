# Every setting the app reads from the environment, read once and validated.
# A bad or missing value stops the app at boot with a message naming the
# variable (config/initializers/app_config.rb). docs/configuration.md describes
# each one.
class AppConfig
  class Error < StandardError; end

  attr_reader :pool, :lease_default_months, :lease_reuse_grace_days, :lease_max_per_user,
              :oidc_issuer, :oidc_client_id, :oidc_client_secret, :oidc_admin_group,
              :local_admin_username, :local_admin_password_hash, :app_url

  def self.current
    @current ||= new(ENV)
  end

  # Tests swap settings in and out with this.
  class << self
    attr_writer :current
  end

  def initialize(env)
    @env = env
    @pool = build_pool
    @lease_default_months = integer('LEASE_DEFAULT_MONTHS', 6, 1..120)
    @lease_reuse_grace_days = integer('LEASE_REUSE_GRACE_DAYS', 30, 0..3650)
    @lease_max_per_user = integer('LEASE_MAX_PER_USER', 10, 1..MAX_PER_USER)
    read_oidc
    read_local_admin
    @app_url = optional('APP_URL')&.chomp('/')
    raise Error, 'APP_URL is required when OIDC is configured' if oidc? && app_url.nil?
  end

  MAX_PER_USER = 10_000

  def oidc? = !oidc_issuer.nil?
  def local_admin? = !local_admin_username.nil?

  private

  def build_pool
    AddressPool.new(subnet: required('MACVLAN_SUBNET'), base_mac: required('MACVLAN_BASE_MAC'),
                    range_start: optional('MACVLAN_RANGE_START'), range_end: optional('MACVLAN_RANGE_END'),
                    gateway: optional('MACVLAN_GATEWAY'))
  rescue AddressPool::Error => e
    raise Error, "MACVLAN_* settings: #{e.message}"
  end

  # All three or none: half an OIDC configuration is a mistake, not a choice.
  def read_oidc
    names = %w[OIDC_ISSUER OIDC_CLIENT_ID OIDC_CLIENT_SECRET]
    values = names.map { |name| optional(name) }
    if values.any? && !values.all?
      missing = names.zip(values).reject(&:last).map(&:first)
      raise Error, "#{missing.join(', ')} must be set too (OIDC needs all of #{names.join(', ')})"
    end
    @oidc_issuer, @oidc_client_id, @oidc_client_secret = values
    @oidc_admin_group = optional('OIDC_ADMIN_GROUP')
  end

  def read_local_admin
    username = optional('LOCAL_ADMIN_USERNAME')
    hash = optional('LOCAL_ADMIN_PASSWORD_HASH')
    raise Error, 'LOCAL_ADMIN_USERNAME and LOCAL_ADMIN_PASSWORD_HASH must be set together' if username.nil? ^ hash.nil?

    if hash
      begin
        BCrypt::Password.new(hash)
      rescue BCrypt::Errors::InvalidHash
        raise Error, 'LOCAL_ADMIN_PASSWORD_HASH is not a bcrypt hash; make one with bin/rails local_admin:hash'
      end
    end
    @local_admin_username = username
    @local_admin_password_hash = hash
  end

  def required(name)
    optional(name) || raise(Error, "#{name} is required; see docs/configuration.md")
  end

  def optional(name)
    value = @env[name].to_s.strip
    value.empty? ? nil : value
  end

  def integer(name, default, range)
    text = optional(name)
    return default if text.nil?

    value = Integer(text, 10)
    raise ArgumentError unless range.cover?(value)

    value
  rescue ArgumentError
    raise Error, "#{name} must be a whole number from #{range.min} to #{range.max}, not #{text.inspect}"
  end
end

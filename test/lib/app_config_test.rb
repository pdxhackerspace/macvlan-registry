require 'test_helper'

class AppConfigTest < ActiveSupport::TestCase
  BASE = { 'MACVLAN_SUBNET' => '10.1.0.0/24', 'MACVLAN_BASE_MAC' => '02:00:00:00:00:00' }.freeze

  def config(env = {}) = AppConfig.new(BASE.merge(env))

  test 'defaults' do
    c = config

    assert_equal 6, c.lease_default_months
    assert_equal 30, c.lease_reuse_grace_days
    assert_equal 10, c.lease_max_per_user
    assert_not c.oidc?
    assert_not c.local_admin?
    assert_equal 254, c.pool.size
  end

  test 'requires the pool settings, naming the variable' do
    error = assert_raises(AppConfig::Error) { AppConfig.new({}) }
    assert_match 'MACVLAN_SUBNET', error.message
    error = assert_raises(AppConfig::Error) { AppConfig.new('MACVLAN_SUBNET' => '10.1.0.0/24') }
    assert_match 'MACVLAN_BASE_MAC', error.message
  end

  test 'reports pool errors under MACVLAN_*' do
    error = assert_raises(AppConfig::Error) { config('MACVLAN_BASE_MAC' => '01:00:00:00:00:00') }
    assert_match(/MACVLAN_\* settings: .*multicast/, error.message)
  end

  test 'validates whole numbers' do
    assert_equal 12, config('LEASE_DEFAULT_MONTHS' => '12').lease_default_months
    %w[0 abc 1.5 121].each do |value|
      error = assert_raises(AppConfig::Error) { config('LEASE_DEFAULT_MONTHS' => value) }
      assert_match 'LEASE_DEFAULT_MONTHS', error.message
    end
  end

  test 'OIDC needs all three settings and APP_URL' do
    oidc = { 'OIDC_ISSUER' => 'https://a.test/', 'OIDC_CLIENT_ID' => 'id', 'OIDC_CLIENT_SECRET' => 's',
             'APP_URL' => 'https://r.test/' }
    c = config(oidc)

    assert_predicate c, :oidc?
    assert_equal 'https://r.test', c.app_url
    error = assert_raises(AppConfig::Error) { config(oidc.except('OIDC_CLIENT_SECRET')) }
    assert_match 'OIDC_CLIENT_SECRET must be set', error.message
    error = assert_raises(AppConfig::Error) { config(oidc.except('APP_URL')) }
    assert_match 'APP_URL', error.message
  end

  test 'the local account needs a username and a bcrypt hash' do
    hash = BCrypt::Password.create('x', cost: 4).to_s

    assert_predicate config('LOCAL_ADMIN_USERNAME' => 'root', 'LOCAL_ADMIN_PASSWORD_HASH' => hash), :local_admin?
    assert_raises(AppConfig::Error) { config('LOCAL_ADMIN_USERNAME' => 'root') }
    error = assert_raises(AppConfig::Error) do
      config('LOCAL_ADMIN_USERNAME' => 'root', 'LOCAL_ADMIN_PASSWORD_HASH' => 'plaintext')
    end
    assert_match 'local_admin:hash', error.message
  end
end

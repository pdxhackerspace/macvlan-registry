# The test environment is used exclusively to run your application's
# test suite. The test database is wiped and recreated between test runs.

# Settings the tests run with, set before config/initializers/app_config.rb
# reads them. Dummy values only. Tests that need others swap AppConfig.current.
{
  'MACVLAN_SUBNET' => '10.20.0.0/24',
  'MACVLAN_RANGE_START' => '10.20.0.10',
  'MACVLAN_RANGE_END' => '10.20.0.20',
  'MACVLAN_GATEWAY' => '10.20.0.1',
  'MACVLAN_BASE_MAC' => '02:42:0a:14:00:00',
  'OIDC_ISSUER' => 'https://auth.example.test/application/o/macvlan-registry/',
  'OIDC_CLIENT_ID' => 'test-client',
  'OIDC_CLIENT_SECRET' => 'test-secret', # not-a-secret
  'OIDC_ADMIN_GROUP' => 'macvlan-admins',
  'LOCAL_ADMIN_USERNAME' => 'admin',
  # bcrypt of "correct horse battery staple", cost 4
  'LOCAL_ADMIN_PASSWORD_HASH' => '$2a$04$arhXguu5ntw2cGj6JN0KbOTrjNdiDT8zmKGCt0MZWhFvUTjw9i9VC', # not-a-secret
  'APP_URL' => 'http://www.example.com'
}.each { |name, value| ENV[name] = value }

Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = ENV['CI'].present?
  config.public_file_server.headers = { 'cache-control' => 'public, max-age=3600' }
  config.consider_all_requests_local = true
  config.cache_store = :null_store
  config.action_dispatch.show_exceptions = :rescuable
  config.action_controller.allow_forgery_protection = false
  config.active_support.deprecation = :stderr
  config.action_controller.raise_on_missing_callback_actions = true
  config.action_controller.action_on_unpermitted_parameters = false
end

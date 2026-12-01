require 'simplecov'
SimpleCov.start 'rails' do
  enable_coverage :branch
  minimum_coverage line: 80
  skip %w[/config/ /db/ /test/]
end

ENV['RAILS_ENV'] ||= 'test'
require_relative '../config/environment'
require 'rails/test_help'
require 'webmock/minitest'

WebMock.disable_net_connect!(allow_localhost: true)
OmniAuth.config.test_mode = true

module ActiveSupport
  class TestCase
    # One worker by default: the suite is small and SimpleCov reports one result.
    parallelize(workers: ENV.fetch('PARALLEL_WORKERS', 1).to_i)

    fixtures :all

    TEST_PASSWORD = 'correct horse battery staple'.freeze

    teardown { AppConfig.current = nil }

    # Runs the block with AppConfig built from the test environment plus `overrides`.
    def with_config(overrides)
      AppConfig.current = AppConfig.new(ENV.to_h.merge(overrides))
      yield
    ensure
      AppConfig.current = nil
    end

    def create_api_key(user, **attributes)
      user.api_keys.create!({ name: 'test key' }.merge(attributes))
    end

    def lease_for(user, **attributes)
      Leases::Allocator.call(owner: user, attributes: { name: 'box' }.merge(attributes), enforce_quota: false)
    end
  end
end

module ActionDispatch
  class IntegrationTest
    def sign_in_as(user)
      if user.local?
        post login_path, params: { username: user.username, password: TEST_PASSWORD }
      else
        OmniAuth.config.mock_auth[:authentik] = OmniAuth::AuthHash.new(
          provider: 'authentik', uid: user.oidc_sub,
          info: { email: user.email, name: user.name, nickname: user.username },
          extra: { raw_info: { preferred_username: user.username, groups: user.admin ? ['macvlan-admins'] : [] } }
        )
        get '/auth/authentik/callback'
      end

      assert_redirected_to root_path
    end

    def api_headers(key) = { 'Authorization' => "Bearer #{key.token}", 'Accept' => 'application/json' }

    def json = response.parsed_body
  end
end

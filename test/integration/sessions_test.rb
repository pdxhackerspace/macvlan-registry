require 'test_helper'

class SessionsTest < ActionDispatch::IntegrationTest
  test 'signed-out visitors are sent to the sign-in page' do
    get root_path

    assert_redirected_to login_path
    get login_path

    assert_response :success
    assert_select 'button', 'Sign in with Authentik'
    assert_select 'input[name=password]'
  end

  test 'the local account signs in and is an admin' do
    post login_path, params: { username: 'admin', password: TEST_PASSWORD }

    assert_redirected_to root_path
    follow_redirect!

    assert_select 'h1', 'All leases'
    assert User.find_by(local: true).admin
  end

  test 'a wrong password or username is refused' do
    post login_path, params: { username: 'admin', password: 'wrong' }

    assert_redirected_to login_path
    post login_path, params: { username: 'nobody', password: TEST_PASSWORD }

    assert_redirected_to login_path
    get root_path

    assert_redirected_to login_path
  end

  test 'OIDC sign-in creates the user' do
    OmniAuth.config.mock_auth[:authentik] = OmniAuth::AuthHash.new(
      provider: 'authentik', uid: 'brand-new', info: { email: 'carol@example.test', name: 'Carol' },
      extra: { raw_info: { preferred_username: 'carol', groups: [] } }
    )
    get '/auth/authentik/callback'

    assert_redirected_to root_path
    follow_redirect!

    assert_select 'h1', 'Your leases'
    assert_equal 'carol', User.find_by(oidc_sub: 'brand-new').username
  end

  test 'a failed OIDC sign-in explains itself' do
    get '/auth/failure', params: { message: 'invalid_credentials' }

    assert_redirected_to login_path
    assert_equal 'Sign-in failed: Invalid credentials', flash[:alert]
  end

  test 'an OIDC sign-in that cannot be linked is refused' do
    OmniAuth.config.mock_auth[:authentik] = OmniAuth::AuthHash.new(
      provider: 'authentik', uid: 'intruder', info: { email: 'alice@example.test' }, extra: { raw_info: {} }
    )
    get '/auth/authentik/callback'

    assert_redirected_to login_path
  end

  test 'signing out' do
    sign_in_as users(:alice)
    delete logout_path

    assert_redirected_to login_path
    get root_path

    assert_redirected_to login_path
  end

  test 'shows only the sign-in methods that are configured' do
    with_config('OIDC_ISSUER' => '', 'OIDC_CLIENT_ID' => '', 'OIDC_CLIENT_SECRET' => '') do
      get login_path

      assert_select 'button', count: 0, text: 'Sign in with Authentik'
      assert_select 'input[name=password]'
    end
    with_config('LOCAL_ADMIN_USERNAME' => '', 'LOCAL_ADMIN_PASSWORD_HASH' => '') do
      get login_path

      assert_select 'input[name=password]', count: 0
      post login_path, params: { username: 'admin', password: TEST_PASSWORD }

      assert_redirected_to login_path
    end
  end
end

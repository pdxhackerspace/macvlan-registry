require 'test_helper'

class OtherUiTest < ActionDispatch::IntegrationTest
  test 'creating an API key shows the token once, uncached' do
    sign_in_as users(:alice)
    get new_api_key_path

    assert_response :success
    post api_keys_path, params: { api_key: { name: 'laptop', read_only: '1' } }

    assert_response :success
    assert_equal 'no-store', response.headers['Cache-Control']
    key = ApiKey.last

    assert key.read_only
    assert_select 'pre.token', text: /\Amvr_/
    get api_keys_path

    assert_select 'td', text: 'laptop'
    assert_select 'pre.token', count: 0
  end

  test 'a blank API key name is refused' do
    sign_in_as users(:alice)
    post api_keys_path, params: { api_key: { name: '' } }

    assert_response :unprocessable_content
  end

  test 'revoking keys: own only, unless admin' do
    bob_key = create_api_key(users(:bob))
    sign_in_as users(:alice)
    delete api_key_path(bob_key)

    assert_response :not_found
    sign_in_as users(:admin)
    get api_keys_path

    assert_select 'td', text: users(:bob).display_name
    delete api_key_path(bob_key)

    assert_predicate bob_key.reload, :revoked?
  end

  test 'an admin creates a key for someone else; a user cannot' do
    sign_in_as users(:alice)
    post api_keys_path, params: { api_key: { name: 'x', owner: users(:bob).id } }

    assert_empty users(:bob).api_keys
    sign_in_as users(:admin)
    get new_api_key_path
    post api_keys_path, params: { api_key: { name: 'x', owner: users(:bob).id } }

    assert_equal 1, users(:bob).api_keys.count
  end

  test 'users pages are for admins' do
    sign_in_as users(:alice)
    get users_path

    assert_redirected_to root_path
    sign_in_as users(:admin)
    get users_path

    assert_select 'a', text: 'Bob'
    get user_path(users(:bob))

    assert_response :success
    get new_user_path
    post users_path, params: { user: { email: 'dave@example.test' } }

    assert_redirected_to user_path(User.by_email('dave@example.test'))
    post users_path, params: { user: { email: '' } }

    assert_response :unprocessable_content
  end

  test 'admins delete users, but not themselves or the local account' do
    sign_in_as users(:admin)
    delete user_path(users(:bob))

    assert_not User.exists?(users(:bob).id)
    delete user_path(users(:admin))

    assert User.exists?(users(:admin).id)
    delete user_path(users(:local))

    assert User.exists?(users(:local).id)
  end

  test 'network page: settings for everyone, usage for admins' do
    sign_in_as users(:alice)
    get network_path

    assert_select 'dd', text: '10.20.0.0/24'
    assert_select 'h2', text: 'Usage', count: 0
    sign_in_as users(:admin)
    leases(:bob_box).update!(ipv4_address: '10.20.0.99')
    get network_path

    assert_select 'h2', text: 'Usage'
    assert_select 'h2', text: 'Outside the pool'
  end

  test 'the health check needs no sign-in' do
    get '/up'

    assert_response :success
  end
end

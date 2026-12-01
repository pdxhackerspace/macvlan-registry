require 'test_helper'

class OtherApiTest < ActionDispatch::IntegrationTest
  setup do
    @alice_key = create_api_key(users(:alice))
    @admin_key = create_api_key(users(:admin))
  end

  test 'me' do
    get api_v1_me_path, headers: api_headers(@alice_key)

    assert_equal 'alice', json.dig('user', 'username')
    assert_not json.dig('user', 'admin')
    assert_equal @alice_key.id, json.dig('api_key', 'id')
  end

  test 'creates an API key and returns the token once' do
    post api_v1_api_keys_path, params: { name: 'ci', read_only: true }, headers: api_headers(@alice_key), as: :json

    assert_response :created
    assert_equal 'no-store', response.headers['Cache-Control']
    token = json.dig('api_key', 'token')

    assert ApiKey.authenticate(token).read_only
    get api_v1_api_key_path(json.dig('api_key', 'id')), headers: api_headers(@alice_key)

    assert_nil json['api_key']['token']
  end

  test 'lists, renames and revokes keys' do
    get api_v1_api_keys_path, headers: api_headers(@alice_key)

    assert_equal [@alice_key.id], json['api_keys'].pluck('id')
    other = create_api_key(users(:alice), name: 'old')
    patch api_v1_api_key_path(other), params: { name: 'renamed' }, headers: api_headers(@alice_key), as: :json

    assert_equal 'renamed', other.reload.name
    delete api_v1_api_key_path(other), headers: api_headers(@alice_key)

    assert_response :no_content
    assert_predicate other.reload, :revoked?
    get api_v1_api_keys_path, headers: api_headers(@alice_key)

    assert_equal 1, json['api_keys'].size
    get api_v1_api_keys_path(include_revoked: true), headers: api_headers(@alice_key)

    assert_equal 2, json['api_keys'].size
  end

  test 'a key can revoke itself' do
    delete api_v1_api_key_path(@alice_key), headers: api_headers(@alice_key)

    assert_response :no_content
    get api_v1_me_path, headers: api_headers(@alice_key)

    assert_response :unauthorized
  end

  test "users cannot see or make other users' keys; admins can" do
    bob_key = create_api_key(users(:bob))
    get api_v1_api_key_path(bob_key), headers: api_headers(@alice_key)

    assert_response :not_found
    post api_v1_api_keys_path, params: { name: 'x', owner: 'bob' }, headers: api_headers(@alice_key), as: :json

    assert_response :forbidden
    post api_v1_api_keys_path, params: { name: 'x', owner: 'bob' }, headers: api_headers(@admin_key), as: :json

    assert_response :created
    assert_equal 'bob', json.dig('api_key', 'owner', 'username')
    delete api_v1_api_key_path(bob_key), headers: api_headers(@admin_key)

    assert_predicate bob_key.reload, :revoked?
  end

  test 'users endpoints are for admins' do
    get api_v1_users_path, headers: api_headers(@alice_key)

    assert_response :forbidden
    get api_v1_users_path, headers: api_headers(@admin_key)

    assert_includes json['users'].pluck('username'), 'bob'
    get api_v1_user_path(users(:bob)), headers: api_headers(@admin_key)

    assert_equal 'bob@example.test', json.dig('user', 'email')
    post api_v1_users_path, params: { email: 'erin@example.test' }, headers: api_headers(@admin_key), as: :json

    assert_response :created
    delete api_v1_user_path(users(:bob)), headers: api_headers(@admin_key)

    assert_response :no_content
    delete api_v1_user_path(users(:admin)), headers: api_headers(@admin_key)

    assert_response :forbidden
  end

  test 'network: settings for users, usage for admins' do
    get api_v1_network_path, headers: api_headers(@alice_key)

    assert_equal({ 'network' => '10.20.0.0/24', 'netmask' => '255.255.255.0', 'prefix' => 24,
                   'gateway' => '10.20.0.1' }, json['network'])
    get api_v1_network_path, headers: api_headers(@admin_key)

    assert_equal 11, json.dig('network', 'size')
    assert_equal 9, json.dig('network', 'usage', 'free')
    assert_equal 2, json.dig('network', 'usage', 'active')
  end
end

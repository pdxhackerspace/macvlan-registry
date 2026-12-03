require 'test_helper'

class LeasesApiTest < ActionDispatch::IntegrationTest
  setup do
    @alice_key = create_api_key(users(:alice))
    @admin_key = create_api_key(users(:admin))
  end

  test 'requires a valid key' do
    get api_v1_leases_path

    assert_response :unauthorized
    assert_equal 'unauthorized', json.dig('error', 'code')
    assert_match 'Bearer', response.headers['WWW-Authenticate']
    get api_v1_leases_path, headers: { 'Authorization' => 'Bearer mvr_nope' }

    assert_response :unauthorized
    @alice_key.revoke!
    get api_v1_leases_path, headers: api_headers(@alice_key)

    assert_response :unauthorized
  end

  test 'lists only visible leases' do
    get api_v1_leases_path, headers: api_headers(@alice_key)

    assert_response :success
    assert_equal ['alice-box'], json['leases'].pluck('name')
    get api_v1_leases_path, headers: api_headers(@admin_key)

    assert_equal %w[alice-box bob-box], json['leases'].pluck('name')
  end

  test 'filters by state and, for admins, owner' do
    leases(:bob_box).pause!
    get api_v1_leases_path(state: 'paused'), headers: api_headers(@admin_key)

    assert_equal ['bob-box'], json['leases'].pluck('name')
    get api_v1_leases_path(owner: 'alice'), headers: api_headers(@admin_key)

    assert_equal ['alice-box'], json['leases'].pluck('name')
    get api_v1_leases_path(owner: 'nobody'), headers: api_headers(@admin_key)

    assert_response :not_found
    get api_v1_leases_path(owner: 'bob'), headers: api_headers(@alice_key)

    assert_response :forbidden
  end

  test 'shows a lease' do
    get api_v1_lease_path(leases(:alice_box)), headers: api_headers(@alice_key)
    lease = json['lease']

    assert_equal '10.20.0.10', lease['ipv4_address']
    assert_equal '02:42:0a:14:00:00', lease['mac_address']
    assert_equal '10.20.0.0/24', lease['network']
    assert_equal '10.20.0.1', lease['gateway']
    assert_equal 'active', lease['state']
    assert lease['in_pool']
    assert_equal 'alice', lease.dig('owner', 'username')
  end

  test "someone else's lease is not found" do
    get api_v1_lease_path(leases(:bob_box)), headers: api_headers(@alice_key)

    assert_response :not_found
    patch api_v1_lease_path(leases(:bob_box)), params: { name: 'x' }, headers: api_headers(@alice_key), as: :json

    assert_response :not_found
  end

  test 'creates a lease' do
    post api_v1_leases_path, params: { name: 'web', hostname: 'web.lab' }, headers: api_headers(@alice_key),
                             as: :json

    assert_response :created
    assert_equal '10.20.0.12', json.dig('lease', 'ipv4_address')
    assert_equal @alice_key, Lease.find(json.dig('lease', 'id')).api_key
  end

  test 'create is idempotent on request_id' do
    params = { name: 'web', request_id: 'abc-123' }
    post api_v1_leases_path, params: params, headers: api_headers(@alice_key), as: :json
    first = json.dig('lease', 'id')
    post api_v1_leases_path, params: params, headers: api_headers(@alice_key), as: :json

    assert_response :ok
    assert_equal first, json.dig('lease', 'id')
    post api_v1_leases_path, params: params, headers: api_headers(create_api_key(users(:bob))), as: :json

    assert_response :conflict
  end

  test 'users cannot use admin options' do
    post api_v1_leases_path, params: { name: 'x', ipv4_address: '10.20.0.15' }, headers: api_headers(@alice_key),
                             as: :json

    assert_response :forbidden
    post api_v1_leases_path, params: { name: 'x', owner: 'bob' }, headers: api_headers(@alice_key), as: :json

    assert_response :forbidden
    post api_v1_leases_path, params: { name: 'x', months: 12 }, headers: api_headers(@alice_key), as: :json

    assert_response :forbidden
  end

  test 'admins create for others, at chosen addresses' do
    post api_v1_leases_path, params: { name: 'x', owner: 'bob@example.test', ipv4_address: '10.20.0.20', months: 3 },
                             headers: api_headers(@admin_key), as: :json

    assert_response :created
    assert_equal 'bob', json.dig('lease', 'owner', 'username')
    assert_equal '10.20.0.20', json.dig('lease', 'ipv4_address')
    post api_v1_leases_path, params: { name: 'x', ipv4_address: '10.20.0.20' }, headers: api_headers(@admin_key),
                             as: :json

    assert_response :conflict
    assert_equal 'address_unavailable', json.dig('error', 'code')
    post api_v1_leases_path, params: { name: 'x', owner: 'nobody' }, headers: api_headers(@admin_key), as: :json

    assert_response :not_found
    post api_v1_leases_path, params: { name: 'x', months: 'lots' }, headers: api_headers(@admin_key), as: :json

    assert_response :bad_request
  end

  test 'validation errors are 422 with details' do
    post api_v1_leases_path, params: { name: '' }, headers: api_headers(@alice_key), as: :json

    assert_response :unprocessable_content
    assert_equal 'invalid', json.dig('error', 'code')
    assert json.dig('error', 'details', 'name')
  end

  test 'a full pool is a 409' do
    with_config('MACVLAN_RANGE_END' => '10.20.0.11') do
      post api_v1_leases_path, params: { name: 'x' }, headers: api_headers(@admin_key), as: :json

      assert_response :conflict
      assert_equal 'pool_exhausted', json.dig('error', 'code')
    end
  end

  test 'updates, then deletes' do
    lease = leases(:alice_box)
    patch api_v1_lease_path(lease), params: { note: 'rack 2' }, headers: api_headers(@alice_key), as: :json

    assert_response :success
    assert_equal 'rack 2', lease.reload.note
    patch api_v1_lease_path(lease), params: { ipv4_address: '10.20.0.19' }, headers: api_headers(@alice_key), as: :json

    assert_response :forbidden
    assert_equal '10.20.0.10', lease.reload.ipv4
    delete api_v1_lease_path(lease), headers: api_headers(@alice_key)

    assert_response :no_content
    assert_not Lease.exists?(lease.id)
  end

  test 'lifecycle actions' do
    lease = leases(:alice_box)
    post pause_api_v1_lease_path(lease), headers: api_headers(@alice_key)

    assert_equal 'paused', json.dig('lease', 'state')
    post resume_api_v1_lease_path(lease), headers: api_headers(@alice_key)

    assert_equal 'active', json.dig('lease', 'state')
    post expire_api_v1_lease_path(lease), headers: api_headers(@alice_key)

    assert_equal 'expired', json.dig('lease', 'state')
    post renew_api_v1_lease_path(lease), headers: api_headers(@alice_key)

    assert_equal 'active', json.dig('lease', 'state')
    post renew_api_v1_lease_path(lease), params: { months: 2 }, headers: api_headers(@alice_key), as: :json

    assert_response :forbidden
    post renew_api_v1_lease_path(lease), params: { months: 2 }, headers: api_headers(@admin_key), as: :json

    assert_in_delta 2.months.from_now, Time.zone.parse(json.dig('lease', 'expires_at')), 5
  end

  test 'read-only keys can only read' do
    key = create_api_key(users(:alice), read_only: true)
    get api_v1_leases_path, headers: api_headers(key)

    assert_response :success
    post api_v1_leases_path, params: { name: 'x' }, headers: api_headers(key), as: :json

    assert_response :forbidden
    assert_equal 'read_only', json.dig('error', 'code')
  end

  test 'chooses, keeps and resets a MAC' do
    post api_v1_leases_path, params: { name: 'cam', mac_address: '02:42:aa:bb:cc:dd' },
                             headers: api_headers(@alice_key), as: :json

    assert_response :created
    assert_equal '02:42:aa:bb:cc:dd', json.dig('lease', 'mac_address')
    lease = Lease.find(json.dig('lease', 'id'))
    patch api_v1_lease_path(lease), params: { note: 'x' }, headers: api_headers(@alice_key), as: :json

    assert_equal '02:42:aa:bb:cc:dd', json.dig('lease', 'mac_address')
    patch api_v1_lease_path(lease), params: { mac_address: nil }, headers: api_headers(@alice_key), as: :json

    assert_equal lease.reload.default_mac, json.dig('lease', 'mac_address')
    patch api_v1_lease_path(lease), params: { mac_address: 'bogus' }, headers: api_headers(@alice_key), as: :json

    assert_response :conflict
    assert_equal 'invalid_address', json.dig('error', 'code')
  end

  test 'admins move a lease' do
    patch api_v1_lease_path(leases(:bob_box)), params: { ipv4_address: '10.20.0.19' }, headers: api_headers(@admin_key),
                                               as: :json

    assert_response :success
    assert_equal '10.20.0.19', json.dig('lease', 'ipv4_address')
    assert_equal '02:42:0a:14:00:09', json.dig('lease', 'mac_address')
  end
end

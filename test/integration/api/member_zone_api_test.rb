require 'test_helper'

class MemberZoneApiTest < ActionDispatch::IntegrationTest
  setup { @key = create_api_key(users(:admin), name: 'memberzone') }

  def call(action, body = {}, key: @key)
    post "/api/v1/member_zone/#{action}", params: body.to_json,
                                          headers: api_headers(key).merge('Content-Type' => 'application/json')
  end

  def issue_input(request_id: SecureRandom.uuid, email: 'member@example.test')
    { request_id: request_id, label: 'docker host',
      member: { uid: '42', username: 'member', name: 'A Member', email: email } }
  end

  test 'needs an admin key' do
    call(:health, key: create_api_key(users(:alice)))

    assert_response :forbidden
  end

  test 'health' do
    call(:health)

    assert_equal({ 'ok' => true, 'message' => '9 of 11 addresses free' }, json)
    with_config('MACVLAN_RANGE_END' => '10.20.0.11') do
      call(:health)

      assert_not json['ok']
    end
  end

  test 'issue creates the member and returns the protocol credential' do
    call(:issue, issue_input)

    assert_response :success
    assert_equal %w[expires_at external_id fields], json.keys.sort
    assert_equal({ 'ipv4_address' => '10.20.0.12', 'mac_address' => '02:42:0a:14:00:02',
                   'network' => '10.20.0.0/24' }, json['fields'])
    assert_equal MemberZone::Issue::FIELDS.sort, json['fields'].keys.sort
    lease = Lease.find(json['external_id'])

    assert_equal 'docker host', lease.name
    assert_equal 'member@example.test', lease.user.email
    assert_not lease.user.admin
    assert_equal lease.expires_at.utc.iso8601, json['expires_at']
  end

  test 'issue is idempotent on request_id and finds existing members' do
    input = issue_input(email: 'ALICE@example.test')
    call(:issue, input)
    first = json['external_id']
    call(:issue, input)

    assert_equal first, json['external_id']
    assert_equal users(:alice), Lease.find(first).user
  end

  test 'issue matches by username when the email is unknown' do
    input = issue_input(email: nil)
    input[:member][:username] = 'bob'
    call(:issue, input)

    assert_equal users(:bob), Lease.find(json['external_id']).user
  end

  test 'issue rejects bad input' do
    call(:issue, issue_input.except(:request_id))

    assert_response :unprocessable_content
    call(:issue, { request_id: 'x', member: {} })

    assert_response :unprocessable_content
    post '/api/v1/member_zone/issue', params: 'not json',
                                      headers: api_headers(@key).merge('Content-Type' => 'text/plain')

    assert_response :bad_request
  end

  test 'issue reports a full pool' do
    with_config('MACVLAN_RANGE_END' => '10.20.0.11') do
      call(:issue, issue_input)

      assert_response :conflict
    end
  end

  test 'revoke expires the lease and tolerates missing ones' do
    lease = leases(:alice_box)
    call(:revoke, { request_id: 'r', external_id: lease.id.to_s, reason: 'member_inactive' })

    assert_equal({ 'ok' => true }, json)
    assert_predicate lease.reload, :expired?
    assert Lease.exists?(lease.id), 'the address stays reserved'
    call(:revoke, { external_id: '999999' })

    assert_response :success
    call(:revoke, {})

    assert_response :bad_request
  end

  test 'pause and resume' do
    lease = leases(:alice_box)
    call(:pause, { external_id: lease.id.to_s })

    assert_predicate lease.reload, :paused?
    call(:resume, { external_id: lease.id.to_s })

    assert_not lease.reload.paused?
    call(:pause, { external_id: '999999' })

    assert_response :not_found
  end
end

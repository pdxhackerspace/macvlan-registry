require 'test_helper'
require 'open3'
require 'puma'

# Runs scripts/member-zone/macvlan-registry the way MemberZone does (an empty
# environment plus the provider's variables, JSON on stdin) against the app
# served on a random local port.
class MemberZoneScriptTest < ActionDispatch::IntegrationTest
  SCRIPT = Rails.root.join('scripts/member-zone/macvlan-registry').to_s

  setup do
    @server = Puma::Server.new(Rails.application, nil, min_threads: 1, max_threads: 1, log_writer: Puma::LogWriter.null)
    @port = @server.add_tcp_listener('127.0.0.1', 0).addr[1]
    @server.run
    @key = create_api_key(users(:admin), name: 'memberzone')
  end

  teardown { @server&.stop(true) }

  def run_script(action, input = '', env: {})
    base = { 'PATH' => ENV.fetch('PATH'), 'MACVLAN_REGISTRY_URL' => "http://127.0.0.1:#{@port}/",
             'MACVLAN_REGISTRY_API_KEY' => @key.token }
    Open3.capture3(base.merge(env), SCRIPT, action, stdin_data: input, unsetenv_others: true)
  end

  test 'describe matches what issue returns' do
    out, _err, status = run_script('describe')

    assert_predicate status, :success?
    schema = JSON.parse(out)

    assert_equal 1, schema['protocol']
    assert_equal MemberZone::Issue::FIELDS, schema['fields'].pluck('key')
    assert(schema['fields'].none? { |field| field['secret'] })
    assert_equal %w[issue revoke health pause resume], schema['actions']
  end

  test 'health' do
    out, err, status = run_script('health')

    assert_predicate status, :success?, err
    assert JSON.parse(out)['ok']
  end

  test 'issue, pause, resume, revoke' do
    input = { request_id: SecureRandom.uuid, label: 'cam', member: { email: 'cam@example.test', username: 'cam' } }
    out, err, status = run_script('issue', input.to_json)

    assert_predicate status, :success?, err
    credential = JSON.parse(out)
    lease = Lease.find(credential['external_id'])

    assert_equal lease.ipv4, credential.dig('fields', 'ipv4_address')

    ref = { request_id: SecureRandom.uuid, external_id: lease.id.to_s, reason: 'key_access_paused' }.to_json

    assert_predicate run_script('pause', ref).last, :success?
    assert_predicate lease.reload, :paused?
    assert_predicate run_script('resume', ref).last, :success?
    assert_not lease.reload.paused?
    assert_predicate run_script('revoke', ref).last, :success?
    assert_predicate lease.reload, :expired?
  end

  test 'exits 2 when not configured' do
    _out, err, status = run_script('health', env: { 'MACVLAN_REGISTRY_API_KEY' => '' })

    assert_equal 2, status.exitstatus
    assert_match 'must be set', err
  end

  test 'exits 1 with the error on stderr when the registry refuses' do
    _out, err, status = run_script('health', env: { 'MACVLAN_REGISTRY_API_KEY' => 'mvr_wrong' })

    assert_equal 1, status.exitstatus
    assert_match 'unauthorized', err
    assert_no_match 'mvr_wrong', err
  end

  test 'exits 64 for an unknown action' do
    assert_equal 64, run_script('rotate').last.exitstatus
  end
end

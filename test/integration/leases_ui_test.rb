require 'test_helper'

class LeasesUiTest < ActionDispatch::IntegrationTest
  test 'a user sees only their own leases' do
    sign_in_as users(:alice)
    get leases_path

    assert_select 'td', text: 'alice-box'
    assert_select 'td', text: 'bob-box', count: 0
    assert_select 'td button[data-copy=?]', leases(:alice_box).ipv4
    assert_select 'td button[data-copy=?]', leases(:alice_box).mac
    get lease_path(leases(:bob_box))

    assert_response :not_found
  end

  test 'the copy script is the only script, and the policy allows only it' do
    sign_in_as users(:alice)
    get leases_path

    assert_select 'script[src*=copy][defer]', count: 1
    assert_select 'script', count: 1
    assert_includes response.headers['Content-Security-Policy'], "script-src 'self'"
  end

  test 'an admin sees everyone, and can filter' do
    sign_in_as users(:admin)
    get leases_path

    assert_select 'a', text: 'alice-box'
    assert_select 'a', text: 'bob-box'
    get leases_path(owner: 'bob', state: 'active')

    assert_select 'a', text: 'bob-box'
    assert_select 'a', text: 'alice-box', count: 0
  end

  test 'a user leases an address' do
    sign_in_as users(:alice)
    get new_lease_path

    assert_response :success
    assert_select 'legend', count: 0, text: 'Admin options'
    post leases_path, params: { lease: { name: 'printer', hostname: 'printer.lab' } }
    lease = Lease.order(:id).last

    assert_redirected_to lease_path(lease)
    assert_equal users(:alice), lease.user
    follow_redirect!

    assert_select 'dd .copyable-value', text: lease.mac
    assert_select 'dd button[data-copy=?][hidden]', lease.mac, text: 'Copy'
    assert_select 'dd button[data-copy=?]', lease.ipv4
  end

  test 'a user cannot use the admin options' do
    sign_in_as users(:alice)
    assert_no_difference('Lease.count') do
      post leases_path, params: { lease: { name: 'x', ipv4_address: '10.20.0.15' } }
      post leases_path, params: { lease: { name: 'x', owner: users(:bob).id } }
    end
  end

  test 'an admin leases a chosen address for someone else' do
    sign_in_as users(:admin)
    get new_lease_path

    assert_select 'legend', text: 'Admin options'
    post leases_path, params: { lease: { name: 'nas', owner: users(:bob).id, ipv4_address: '10.20.0.18', months: 1 } }
    lease = Lease.find_by(name: 'nas')

    assert_equal users(:bob), lease.user
    assert_equal '10.20.0.18', lease.ipv4
  end

  test 'invalid input re-renders the form' do
    sign_in_as users(:alice)
    post leases_path, params: { lease: { name: 'x', hostname: 'not valid!' } }

    assert_response :unprocessable_content
  end

  test 'allocation errors are shown' do
    sign_in_as users(:admin)
    post leases_path, params: { lease: { name: 'x', ipv4_address: '10.20.0.10' } }

    assert_match 'already leased', flash[:alert]
  end

  test 'lifecycle buttons' do
    sign_in_as users(:alice)
    lease = leases(:alice_box)
    post pause_lease_path(lease)

    assert_predicate lease.reload, :paused?
    post resume_lease_path(lease)

    assert_not lease.reload.paused?
    post expire_lease_path(lease)

    assert_predicate lease.reload, :expired?
    post renew_lease_path(lease)

    assert_in_delta 6.months.from_now, lease.reload.expires_at, 5
  end

  test 'only admins renew for a chosen number of months' do
    sign_in_as users(:alice)
    post renew_lease_path(leases(:alice_box)), params: { months: 24 }

    assert_match 'Only admins', flash[:alert]
    sign_in_as users(:admin)
    post renew_lease_path(leases(:alice_box)), params: { months: 24 }

    assert_in_delta 24.months.from_now, leases(:alice_box).reload.expires_at, 5
  end

  test 'edit and delete' do
    sign_in_as users(:alice)
    lease = leases(:alice_box)
    get edit_lease_path(lease)

    assert_response :success
    patch lease_path(lease), params: { lease: { name: 'renamed' } }

    assert_equal 'renamed', lease.reload.name
    patch lease_path(lease), params: { lease: { name: 'x', ipv4_address: '10.20.0.19' } }

    assert_match 'Only admins', flash[:alert]
    assert_equal '10.20.0.10', lease.reload.ipv4
    patch lease_path(lease), params: { lease: { name: '' } }

    assert_response :unprocessable_content
    delete lease_path(lease)

    assert_not Lease.exists?(lease.id)
  end

  test 'a user cannot change someone else’s lease' do
    sign_in_as users(:alice)
    post expire_lease_path(leases(:bob_box))

    assert_response :not_found
    delete lease_path(leases(:bob_box))

    assert_response :not_found
    assert Lease.exists?(leases(:bob_box).id)
  end

  test 'the new form suggests the next MAC, and a user may choose one' do
    sign_in_as users(:alice)
    get new_lease_path

    assert_select 'input[name=?][placeholder=?]', 'lease[mac_address]', '02:42:0a:14:00:02'
    post leases_path, params: { lease: { name: 'cam', mac_address: '02:42:aa:bb:cc:dd' } }
    lease = Lease.find_by(name: 'cam')

    assert_equal '02:42:aa:bb:cc:dd', lease.mac
    assert_equal '10.20.0.12', lease.ipv4
  end

  test 'a user changes and resets a MAC' do
    sign_in_as users(:alice)
    lease = leases(:alice_box)
    get edit_lease_path(lease)

    assert_select 'input[name=?][placeholder=?]', 'lease[mac_address]', '02:42:0a:14:00:00'
    assert_select 'input[name=?]', 'lease[ipv4_address]', count: 0
    patch lease_path(lease), params: { lease: { name: 'alice-box', mac_address: '02:42:aa:00:00:07' } }

    assert_equal '02:42:aa:00:00:07', lease.reload.mac
    get edit_lease_path(lease)

    assert_select 'input[name=?][value=?]', 'lease[mac_address]', '02:42:aa:00:00:07'
    patch lease_path(lease), params: { lease: { name: 'alice-box', mac_address: '' } }

    assert_equal '02:42:0a:14:00:00', lease.reload.mac
  end

  test 'a taken or unusable MAC re-renders the edit form' do
    sign_in_as users(:alice)
    lease = leases(:alice_box)
    patch lease_path(lease), params: { lease: { name: 'alice-box', mac_address: '02:42:0a:14:00:01' } }

    assert_response :unprocessable_content
    assert_match 'already leased', response.body
    patch lease_path(lease), params: { lease: { name: 'alice-box', mac_address: '03:00:00:00:00:01' } }

    assert_response :unprocessable_content
    assert_match 'multicast', response.body
    assert_equal '02:42:0a:14:00:00', lease.reload.mac
  end

  test 'an admin moves a lease to another address' do
    sign_in_as users(:admin)
    lease = leases(:bob_box)
    get edit_lease_path(lease)

    assert_select 'input[name=?][value=?]', 'lease[ipv4_address]', '10.20.0.11'
    patch lease_path(lease), params: { lease: { name: 'bob-box', ipv4_address: '10.20.0.17', mac_address: '' } }

    assert_redirected_to lease_path(lease)
    assert_equal '10.20.0.17', lease.reload.ipv4
    assert_equal '02:42:0a:14:00:07', lease.mac
  end
end

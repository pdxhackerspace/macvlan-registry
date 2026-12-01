require 'test_helper'

class LeaseTest < ActiveSupport::TestCase
  setup { @lease = leases(:alice_box) }

  test 'state is derived' do
    assert_equal 'active', @lease.state
    @lease.pause!

    assert_equal 'paused', @lease.state
    @lease.expire!

    assert_equal 'expired', @lease.state, 'expiry wins over pause'
    @lease.resume!

    assert_equal 'expired', @lease.state
  end

  test 'renew sets the expiry from now' do
    travel_to Time.zone.parse('2027-01-15 12:00') do
      @lease.renew!

      assert_equal Time.zone.parse('2027-07-15 12:00'), @lease.expires_at
      @lease.renew!(2)

      assert_equal Time.zone.parse('2027-03-15 12:00'), @lease.expires_at
    end
  end

  test 'scopes by state' do
    leases(:bob_box).pause!
    @lease.expire!
    lease_for(users(:alice))

    assert_equal 1, Lease.active.count
    assert_equal [leases(:bob_box)], Lease.paused.to_a
    assert_equal [@lease], Lease.expired.to_a
    assert_equal [@lease], Lease.in_state('expired').to_a
    assert_equal 3, Lease.in_state('bogus').count
  end

  test 'reclaimable after the grace period' do
    @lease.update!(expires_at: 29.days.ago)

    assert_empty Lease.reclaimable
    @lease.update!(expires_at: 31.days.ago)

    assert_equal [@lease], Lease.reclaimable.to_a
  end

  test 'validates hostnames' do
    @lease.hostname = 'web-1.lab.example'

    assert_predicate @lease, :valid?
    @lease.hostname = '-bad_host'

    assert_not @lease.valid?
  end

  test 'knows whether its address is still in the pool' do
    assert_predicate @lease, :in_pool?
    with_config('MACVLAN_RANGE_START' => '10.20.0.15') { assert_not @lease.in_pool? }
  end

  test 'addresses are unique in the database' do
    copy = Lease.new(user: users(:bob), name: 'x', ipv4_address: @lease.ipv4, mac_address: '02:00:00:00:00:99',
                     expires_at: 1.day.from_now)

    assert_not copy.valid?
    assert_raises(ActiveRecord::RecordNotUnique) { copy.save!(validate: false) }
  end
end

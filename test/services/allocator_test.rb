require 'test_helper'

class AllocatorTest < ActiveSupport::TestCase
  def allocate(owner = users(:alice), **)
    Leases::Allocator.call(owner: owner, attributes: { name: 'new' }, **)
  end

  test 'takes the lowest free address and its MAC' do
    lease = allocate

    assert_equal '10.20.0.12', lease.ipv4
    assert_equal '02:42:0a:14:00:02', lease.mac
    assert_equal users(:alice), lease.user
    assert_in_delta 6.months.from_now, lease.expires_at, 5
  end

  test 'fills gaps' do
    leases(:alice_box).destroy!

    assert_equal '10.20.0.10', allocate.ipv4
  end

  test 'honours months' do
    assert_in_delta 2.months.from_now, allocate(months: 2).expires_at, 5
  end

  test 'gives a requested address' do
    lease = allocate(requested_address: '10.20.0.15')

    assert_equal '10.20.0.15', lease.ipv4
    assert_equal '02:42:0a:14:00:05', lease.mac
  end

  test 'refuses a requested address that is taken or outside the pool' do
    assert_raises(Leases::Allocator::AddressUnavailable) { allocate(requested_address: '10.20.0.10') }
    assert_raises(Leases::Allocator::AddressUnavailable) { allocate(requested_address: '10.20.0.1') }
    assert_raises(Leases::Allocator::AddressUnavailable) { allocate(requested_address: '10.20.0.21') }
  end

  test 'reclaims a requested address past the grace period' do
    leases(:alice_box).update!(expires_at: 40.days.ago)

    assert_equal '10.20.0.10', allocate(users(:bob), requested_address: '10.20.0.10').ipv4
    assert_not Lease.exists?(leases(:alice_box).id)
  end

  test 'keeps an expired address during the grace period' do
    leases(:alice_box).update!(expires_at: 1.day.ago)
    assert_raises(Leases::Allocator::AddressUnavailable) { allocate(requested_address: '10.20.0.10') }
  end

  test 'when the pool is full, reclaims the lease that expired longest ago' do
    9.times { allocate(users(:admin), enforce_quota: false) }

    assert_equal 11, Lease.count
    assert_raises(Leases::Allocator::PoolExhausted) { allocate(users(:admin), enforce_quota: false) }

    leases(:bob_box).update!(expires_at: 31.days.ago)
    leases(:alice_box).update!(expires_at: 60.days.ago)
    lease = allocate(users(:admin), enforce_quota: false)

    assert_equal '10.20.0.10', lease.ipv4
    assert Lease.exists?(leases(:bob_box).id)
  end

  test 'enforces the per-user limit unless told not to' do
    with_config('LEASE_MAX_PER_USER' => '2') do
      allocate
      error = assert_raises(Leases::Allocator::QuotaExceeded) { allocate }
      assert_equal 'quota_exceeded', error.code
      assert allocate(enforce_quota: false)
    end
  end

  test 'expired leases do not count toward the limit' do
    with_config('LEASE_MAX_PER_USER' => '1') do
      leases(:alice_box).expire!

      assert allocate
    end
  end

  test 'skips addresses whose MAC is held by a lease from an older configuration' do
    Lease.create!(user: users(:bob), name: 'old', ipv4_address: '10.20.0.200', mac_address: '02:42:0a:14:00:02',
                  expires_at: 1.month.from_now)

    assert_equal '10.20.0.13', allocate.ipv4
  end

  test 'gives a chosen MAC with the next free address' do
    lease = allocate(requested_mac: '02-42-AA-00-00-01')

    assert_equal '10.20.0.12', lease.ipv4
    assert_equal '02:42:aa:00:00:01', lease.mac
  end

  test 'refuses a chosen MAC that is taken or unusable' do
    assert_raises(Leases::Allocator::AddressUnavailable) { allocate(requested_mac: '02:42:0a:14:00:01') }
    error = assert_raises(Leases::Allocator::InvalidAddress) { allocate(requested_mac: '01:42:00:00:00:01') }
    assert_match 'multicast', error.message
    assert_raises(Leases::Allocator::InvalidAddress) { allocate(requested_mac: '00:42:00:00:00:01') }
    assert_raises(Leases::Allocator::InvalidAddress) { allocate(requested_mac: 'nope') }
  end

  test 'a chosen MAC frees the derived MAC of the next address for later' do
    allocate(requested_mac: '02:42:aa:00:00:01')

    assert_equal '02:42:0a:14:00:03', allocate.mac
  end

  test 'previews the next address' do
    assert_equal({ ipv4_address: '10.20.0.12', mac_address: '02:42:0a:14:00:02' }, Leases::Allocator.preview)
  end

  test 'moves a lease, and its default MAC follows' do
    lease = Leases::Allocator.reassign(leases(:alice_box), ipv4_address: '10.20.0.15', attributes: { note: 'moved' })

    assert_equal '10.20.0.15', lease.reload.ipv4
    assert_equal '02:42:0a:14:00:05', lease.mac
    assert_equal 'moved', lease.note
  end

  test 'a chosen MAC stays put when the lease moves, until reset' do
    lease = leases(:alice_box)
    Leases::Allocator.reassign(lease, mac_address: '02:42:aa:00:00:09')

    assert_equal '02:42:aa:00:00:09', lease.reload.mac
    assert_predicate lease, :custom_mac?
    Leases::Allocator.reassign(lease, ipv4_address: '10.20.0.16')

    assert_equal '02:42:aa:00:00:09', lease.reload.mac
    Leases::Allocator.reassign(lease, mac_address: Leases::Allocator::DEFAULT_MAC)

    assert_equal '02:42:0a:14:00:06', lease.reload.mac
    assert_not lease.custom_mac?
  end

  test 'keeping its own address or MAC is not a conflict' do
    lease = Leases::Allocator.reassign(leases(:alice_box), ipv4_address: '10.20.0.10',
                                                           mac_address: '02:42:0a:14:00:00')

    assert_equal '10.20.0.10', lease.ipv4
  end

  test 'refuses to move onto a taken address or MAC' do
    lease = leases(:alice_box)

    assert_raises(Leases::Allocator::AddressUnavailable) { Leases::Allocator.reassign(lease, ipv4_address: '10.20.0.11') }
    assert_raises(Leases::Allocator::AddressUnavailable) { Leases::Allocator.reassign(lease, ipv4_address: '10.20.0.1') }
    assert_raises(Leases::Allocator::AddressUnavailable) do
      Leases::Allocator.reassign(lease, mac_address: '02:42:0a:14:00:01')
    end
    assert_equal '10.20.0.10', lease.reload.ipv4
    assert_equal '02:42:0a:14:00:00', lease.mac
  end

  test 'moving reclaims an address past the grace period' do
    leases(:bob_box).update!(expires_at: 40.days.ago)
    Leases::Allocator.reassign(leases(:alice_box), ipv4_address: '10.20.0.11')

    assert_not Lease.exists?(leases(:bob_box).id)
    assert_equal '02:42:0a:14:00:01', leases(:alice_box).reload.mac
  end

  test 'a lease outside the pool keeps its MAC when reset' do
    lease = Lease.create!(user: users(:bob), name: 'old', ipv4_address: '10.20.0.200',
                          mac_address: '02:42:0a:14:00:be', expires_at: 1.month.from_now)
    Leases::Allocator.reassign(lease, mac_address: Leases::Allocator::DEFAULT_MAC)

    assert_equal '02:42:0a:14:00:be', lease.reload.mac
  end
end

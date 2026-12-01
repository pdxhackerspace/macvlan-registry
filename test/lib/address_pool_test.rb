require 'test_helper'

class AddressPoolTest < ActiveSupport::TestCase
  def pool(**)
    AddressPool.new(subnet: '192.168.50.0/24', base_mac: '02:42:c0:a8:32:00', **)
  end

  test 'a /24 hands out .1 to .254' do
    p = pool

    assert_equal '192.168.50.1', p.range_start.to_s
    assert_equal '192.168.50.254', p.range_end.to_s
    assert_equal 254, p.size
    assert_equal '255.255.255.0', p.netmask
    assert_equal '192.168.50.0/24', p.cidr
  end

  test 'the MAC is the base MAC plus the index' do
    p = pool(range_start: '192.168.50.100')

    assert_equal '192.168.50.100', p.address_for(0).to_s
    assert_equal '02:42:c0:a8:32:00', p.mac_for(0).to_s
    assert_equal '192.168.50.110', p.address_for(10).to_s
    assert_equal '02:42:c0:a8:32:0a', p.mac_for(10).to_s
    assert_equal 10, p.index_of('192.168.50.110')
  end

  test 'the MAC carries across octets' do
    assert_equal '02:42:c0:a8:33:00', pool(base_mac: '02:42:c0:a8:32:ff').mac_for(1).to_s
  end

  test 'the gateway is never allocatable and does not count' do
    p = pool(range_start: '192.168.50.1', range_end: '192.168.50.10', gateway: '192.168.50.1')

    assert_equal 9, p.size
    assert_not p.allocatable?('192.168.50.1')
    assert p.allocatable?('192.168.50.2')
    assert_equal 1, p.each_index.first
    assert_equal 9, p.each_index.count
  end

  test 'a gateway outside the range does not change the size' do
    assert_equal 11, pool(range_start: '192.168.50.10', range_end: '192.168.50.20', gateway: '192.168.50.1').size
  end

  test 'addresses outside the range are not allocatable' do
    p = pool(range_start: '192.168.50.10', range_end: '192.168.50.20')

    assert_not p.allocatable?('192.168.50.9')
    assert_not p.allocatable?('192.168.50.21')
    assert_not p.allocatable?('10.0.0.1')
    assert_not p.allocatable?('nonsense')
    assert_nil p.index_of('192.168.50.21')
  end

  test 'a /31 has two usable addresses and a /32 one' do
    assert_equal 2, pool(subnet: '192.168.50.0/31').size
    assert_equal 1, pool(subnet: '192.168.50.7/32').size
  end

  test 'a /30 has two hosts' do
    p = pool(subnet: '192.168.50.4/30')

    assert_equal(%w[192.168.50.5 192.168.50.6], p.each_index.map { |i| p.address_for(i).to_s })
  end

  test 'rejects bad settings' do
    {
      { subnet: 'nonsense' } => /not an IPv4 network/,
      { subnet: '192.168.50.0' } => /prefix length/,
      { subnet: 'fd00::/64' } => /not an IPv4 network/,
      { range_start: '10.0.0.1' } => /not inside/,
      { range_end: 'x' } => /not an IPv4 address/,
      { range_start: '192.168.50.20', range_end: '192.168.50.10' } => /after range end/,
      { subnet: '10.0.0.0/8' } => /at most/,
      { subnet: '192.168.50.1/32', gateway: '192.168.50.1' } => /no addresses/,
      { base_mac: '02:ff:ff:ff:ff:f0' } => /changing the first octet/,
      { base_mac: '03:00:00:00:00:00' } => /multicast/,
      { base_mac: '00:11:22:33:44:55' } => /locally administered/,
      { base_mac: '02:42:c0:a8:32' } => /aa:bb:cc/
    }.each do |options, message|
      error = assert_raises(AddressPool::Error, options.inspect) { pool(**options) }
      assert_match message, error.message
    end
  end

  test 'accepts dashes in a MAC address' do
    assert_equal '02:42:c0:a8:32:00', pool(base_mac: '02-42-C0-A8-32-00').base_mac.to_s
  end

  test 'to_h describes the pool' do
    assert_equal({ network: '192.168.50.0/24', netmask: '255.255.255.0', prefix: 24, gateway: nil,
                   range_start: '192.168.50.1', range_end: '192.168.50.254', base_mac: '02:42:c0:a8:32:00',
                   size: 254 }, pool.to_h)
  end
end

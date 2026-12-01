require 'ipaddr'

# The block of IPv4 addresses the registry hands out, and the MAC address that
# goes with each one. Plain Ruby: no database, no Rails.
#
# Every address in the pool has an index, its offset from the first address of
# the pool. Its MAC address is the base MAC plus that index, so an address and
# its MAC always travel together and can never collide independently.
class AddressPool
  class Error < StandardError; end

  # Loading every lease into memory to find a free address stays cheap up to
  # here; a /16 is far more than one MACVLAN segment will ever hold.
  MAX_SIZE = 65_536

  attr_reader :network, :range_start, :range_end, :gateway, :base_mac

  def initialize(subnet:, base_mac:, range_start: nil, range_end: nil, gateway: nil)
    @network = parse_network(subnet)
    @base_mac = MacAddress.parse(base_mac)
    @gateway = parse_member_address(gateway, 'gateway') if gateway.present?
    @range_start = range_start.present? ? parse_member_address(range_start, 'range start') : first_host
    @range_end = range_end.present? ? parse_member_address(range_end, 'range end') : last_host
    validate!
  end

  def cidr = "#{network}/#{prefix}"
  delegate :prefix, to: :network
  def netmask = IPAddr.new('255.255.255.255').mask(prefix).to_s

  # Number of addresses that can be handed out (the gateway is never one).
  def size = span - (gateway_in_range? ? 1 : 0)

  def address_for(index) = IPAddr.new(range_start.to_i + index, Socket::AF_INET)

  def mac_for(index) = base_mac + index

  def index_of(address)
    ip = to_ip(address)
    return nil unless ip

    offset = ip.to_i - range_start.to_i
    offset.between?(0, span - 1) ? offset : nil
  end

  # True when the address may be handed out: inside the range and not the gateway.
  def allocatable?(address)
    index = index_of(address)
    !index.nil? && address_for(index) != gateway
  end

  # Every allocatable index, lowest first.
  def each_index
    return enum_for(:each_index) unless block_given?

    gateway_index = gateway && index_of(gateway)
    span.times { |index| yield index unless index == gateway_index }
  end

  def to_h
    { network: cidr, netmask: netmask, prefix: prefix, gateway: gateway&.to_s,
      range_start: range_start.to_s, range_end: range_end.to_s, base_mac: base_mac.to_s, size: size }
  end

  private

  def span = range_end.to_i - range_start.to_i + 1

  def gateway_in_range? = gateway.present? && !index_of(gateway).nil?

  def parse_network(subnet)
    ip = IPAddr.new(subnet.to_s.strip)
    raise Error, "#{subnet.inspect} is not an IPv4 network" unless ip.ipv4?
    raise Error, "#{subnet.inspect} needs a prefix length, e.g. /24" unless subnet.to_s.include?('/')

    ip
  rescue IPAddr::Error
    raise Error, "#{subnet.inspect} is not an IPv4 network"
  end

  def parse_member_address(value, what)
    ip = to_ip(value)
    raise Error, "#{what} #{value.inspect} is not an IPv4 address" unless ip
    raise Error, "#{what} #{value} is not inside #{cidr}" unless network.include?(ip)

    ip
  end

  def to_ip(value)
    ip = value.is_a?(IPAddr) ? value : IPAddr.new(value.to_s.strip)
    ip.ipv4? && ip.prefix == 32 ? ip : nil
  rescue IPAddr::Error
    nil
  end

  # A /31 or /32 has no network or broadcast address to skip (RFC 3021).
  def first_host = prefix >= 31 ? network_range.first : IPAddr.new(network.to_i + 1, Socket::AF_INET)
  def last_host = prefix >= 31 ? network_range.last : IPAddr.new(network_range.last.to_i - 1, Socket::AF_INET)
  def network_range = network.to_range

  def validate!
    raise Error, "range start #{range_start} is after range end #{range_end}" if range_start.to_i > range_end.to_i
    raise Error, "range #{range_start}-#{range_end} has #{span} addresses; at most #{MAX_SIZE}" if span > MAX_SIZE
    raise Error, 'the pool has no addresses to hand out' if size < 1

    validate_mac_range!
  end

  # Crossing into another first octet would change the unicast and
  # locally-administered bits checked in MacAddress.parse.
  def validate_mac_range!
    last_mac = base_mac + (span - 1)
    return if last_mac.first_octet == base_mac.first_octet

    raise Error, "base MAC #{base_mac} plus #{span} addresses reaches #{last_mac}, changing the first octet; " \
                 'choose a lower base MAC'
  end
end

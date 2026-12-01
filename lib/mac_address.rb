# A 48-bit MAC address, as an integer that prints as aa:bb:cc:dd:ee:ff.
class MacAddress
  include Comparable

  FORMAT = /\A\h{2}([:-])\h{2}(\1\h{2}){4}\z/

  attr_reader :to_i

  # A base MAC must be one a container may use: unicast (bit 0 of the first
  # octet clear) and locally administered (bit 1 set), so it cannot clash with
  # a vendor-assigned address on the same segment.
  def self.parse(value)
    text = value.to_s.strip
    raise AddressPool::Error, "MAC address #{value.inspect} is not in aa:bb:cc:dd:ee:ff form" unless FORMAT.match?(text)

    mac = new(text.delete(':-').to_i(16))
    raise AddressPool::Error, "MAC address #{mac} is multicast; the first octet must be even" if mac.first_octet.odd?
    unless mac.first_octet.anybits?(0x02)
      raise AddressPool::Error, "MAC address #{mac} is not locally administered; " \
                                'the first octet must have bit 1 set (x2, x6, xa or xe)'
    end

    mac
  end

  def initialize(integer)
    @to_i = integer
  end

  def first_octet = to_i >> 40

  def +(other) = self.class.new(to_i + other)

  def <=>(other) = to_i <=> other.to_i

  def to_s = format('%012x', to_i).scan(/../).join(':')
end

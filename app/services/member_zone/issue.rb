module MemberZone
  # MemberZone's `issue`: finds or creates the member, leases them an address,
  # and returns the protocol's credential JSON. Idempotent on request_id, as
  # the protocol allows, so a retried issue returns the same lease.
  class Issue
    class Error < StandardError; end

    # Must match the fields `describe` declares in the shell script.
    FIELDS = %w[ipv4_address mac_address network].freeze

    def self.call(...) = new(...).call

    def initialize(input, api_key:)
      @input = input
      @api_key = api_key
    end

    def call
      request_id = @input['request_id'].to_s.presence || raise(Error, 'request_id is required')
      lease = Lease.find_by(request_id: request_id) || allocate(request_id)
      credential(lease)
    end

    private

    def allocate(request_id)
      Leases::Allocator.call(owner: member, enforce_quota: false,
                             attributes: { name: @input['label'].to_s.strip.presence || 'MemberZone',
                                           note: 'Issued by MemberZone', request_id: request_id,
                                           api_key: @api_key })
    end

    # Matched on email, then username; created if neither is known. The user
    # is linked to their Authentik account by email when they first sign in.
    def member
      info = @input['member'].is_a?(Hash) ? @input['member'] : {}
      email = info['email'].to_s.strip.presence
      username = info['username'].to_s.strip.presence
      raise Error, 'member needs an email or a username' unless email || username

      User.by_email(email) || (username && User.find_by(username: username, local: false)) ||
        User.create!(email: email, username: username, name: info['name'].to_s.strip.presence)
    end

    def credential(lease)
      {
        external_id: lease.id.to_s,
        fields: { ipv4_address: lease.ipv4, mac_address: lease.mac, network: AppConfig.current.pool.cidr },
        expires_at: lease.expires_at.utc.iso8601
      }
    end
  end
end

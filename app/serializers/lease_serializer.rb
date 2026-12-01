module LeaseSerializer
  def self.call(lease)
    pool = AppConfig.current.pool
    {
      id: lease.id,
      name: lease.name,
      hostname: lease.hostname,
      note: lease.note,
      state: lease.state,
      ipv4_address: lease.ipv4,
      mac_address: lease.mac,
      network: pool.cidr,
      gateway: pool.gateway&.to_s,
      in_pool: lease.in_pool?,
      owner: UserSerializer.brief(lease.user),
      expires_at: lease.expires_at.iso8601,
      paused_at: lease.paused_at&.iso8601,
      request_id: lease.request_id,
      created_at: lease.created_at.iso8601,
      updated_at: lease.updated_at.iso8601
    }
  end
end

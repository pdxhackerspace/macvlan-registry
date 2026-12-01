module ApiKeySerializer
  def self.call(key)
    {
      id: key.id,
      name: key.name,
      prefix: key.token_prefix,
      state: key.state,
      read_only: key.read_only,
      owner: UserSerializer.brief(key.user),
      expires_at: key.expires_at&.iso8601,
      revoked_at: key.revoked_at&.iso8601,
      last_used_at: key.last_used_at&.iso8601,
      created_at: key.created_at.iso8601
    }
  end
end

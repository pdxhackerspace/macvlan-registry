module UserSerializer
  def self.brief(user)
    { id: user.id, username: user.username, email: user.email, name: user.name }
  end

  def self.call(user)
    brief(user).merge(admin: user.admin, local: user.local, last_login_at: user.last_login_at&.iso8601,
                      created_at: user.created_at.iso8601)
  end
end

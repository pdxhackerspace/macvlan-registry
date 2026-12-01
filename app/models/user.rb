# A person who can own leases and API keys. Created at first OIDC sign-in, by
# an admin, or by MemberZone issuing a lease for a member. The local account
# from .env is a User too, flagged `local`, and is always an admin.
class User < ApplicationRecord
  has_many :leases, dependent: :delete_all
  has_many :api_keys, dependent: :delete_all

  normalizes :email, with: ->(email) { email.strip.downcase.presence }
  normalizes :username, :name, with: ->(value) { value.strip.presence }

  validates :email, uniqueness: { case_sensitive: false }, allow_nil: true
  validates :oidc_sub, uniqueness: true, allow_nil: true
  validate :identifiable

  scope :ordered, -> { order(Arel.sql('lower(coalesce(name, username, email))')) }

  def self.by_email(email)
    email.blank? ? nil : find_by(email: email.to_s.strip.downcase)
  end

  # Finds a user from what an API caller wrote: an id, an email or a username.
  def self.lookup(identifier)
    text = identifier.to_s.strip
    return nil if text.empty?

    (text.match?(/\A\d+\z/) && find_by(id: text)) || by_email(text) || find_by(username: text)
  end

  # The local account named in .env, created on first sign-in.
  def self.local_admin(username)
    user = find_or_initialize_by(local: true)
    user.update!(username: username, admin: true, last_login_at: Time.current)
    user
  end

  def display_name = name.presence || username.presence || email

  def active_lease_count = leases.live.count

  private

  def identifiable
    errors.add(:base, 'needs an email or a username') if email.blank? && username.blank?
  end
end

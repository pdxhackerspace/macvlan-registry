module Users
  # Finds or creates the user for an OIDC sign-in, and refreshes their details
  # and admin flag from the claims every time. A user MemberZone created before
  # their first sign-in (no subject yet) is linked by email.
  class FromOidc
    class Error < StandardError; end

    def self.call(...) = new(...).call

    def initialize(auth, admin_group:)
      @auth = auth
      @admin_group = admin_group
    end

    def call
      raise Error, 'The identity provider sent no user' if subject.blank?

      user = User.find_by(oidc_sub: subject) || unclaimed_user_with_email || User.new(oidc_sub: subject)
      user.update!(oidc_sub: subject, email: info['email'], username: username, name: info['name'],
                   admin: admin?, last_login_at: Time.current)
      user
    rescue ActiveRecord::RecordInvalid => e
      raise Error, "Could not sign you in: #{e.record.errors.full_messages.to_sentence}"
    end

    private

    def subject = @auth&.uid.to_s
    def info = @auth.info || {}
    def raw = @auth.extra&.raw_info || {}

    def username = raw['preferred_username'].presence || info['nickname']

    def unclaimed_user_with_email
      user = User.by_email(info['email'])
      user if user && user.oidc_sub.nil? && !user.local?
    end

    # Authentik puts the user's group names in the `groups` claim.
    def admin?
      return false if @admin_group.blank?

      Array(raw['groups']).map(&:to_s).include?(@admin_group)
    end
  end
end

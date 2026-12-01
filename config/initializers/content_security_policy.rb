# The UI is server-rendered HTML with no JavaScript, so the policy can be strict.
# https://guides.rubyonrails.org/security.html#content-security-policy-header
issuer = AppConfig.current.oidc_issuer unless ENV['SECRET_KEY_BASE_DUMMY']

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :none
    policy.style_src :self
    policy.img_src :self, :data
    # The Authentik button posts here, then redirects to the issuer; browsers apply
    # form-action to that redirect too.
    policy.form_action :self, *[issuer].compact.map { |url| URI.join(url, '/').to_s }
    policy.base_uri :none
    policy.frame_ancestors :none
  end
end

# Sign-in through Authentik (or any OIDC provider), offered only when
# OIDC_ISSUER, OIDC_CLIENT_ID and OIDC_CLIENT_SECRET are all set.
# Options: https://github.com/omniauth/omniauth_openid_connect#options-overview
OmniAuth.config.logger = Rails.logger
OmniAuth.config.allowed_request_methods = [:post]

Rails.application.config.middleware.use OmniAuth::Builder do
  config = AppConfig.current unless ENV['SECRET_KEY_BASE_DUMMY']
  next unless config&.oidc?

  provider :openid_connect,
           name: :authentik,
           issuer: config.oidc_issuer,
           discovery: true,
           scope: %i[openid email profile],
           response_type: :code,
           pkce: true,
           client_options: {
             identifier: config.oidc_client_id,
             secret: config.oidc_client_secret,
             redirect_uri: "#{config.app_url}/auth/authentik/callback"
           }
end

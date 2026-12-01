# Sign-in: Authentik (OIDC) and the one local account from .env.
class SessionsController < ApplicationController
  skip_before_action :require_sign_in, only: %i[new create omniauth failure]

  rate_limit to: 10, within: 3.minutes, only: :create,
             with: -> { redirect_to login_path, alert: 'Too many sign-in attempts. Wait a few minutes.' }

  def new
    redirect_to root_path if current_user
    @config = AppConfig.current
  end

  # The local account.
  def create
    config = AppConfig.current
    if config.local_admin? && local_credentials_match?(config)
      sign_in(User.local_admin(config.local_admin_username))
      redirect_to root_path
    else
      redirect_to login_path, alert: 'Wrong username or password.'
    end
  end

  # The OIDC callback.
  def omniauth
    user = Users::FromOidc.call(request.env['omniauth.auth'], admin_group: AppConfig.current.oidc_admin_group)
    sign_in(user)
    redirect_to root_path
  rescue Users::FromOidc::Error => e
    redirect_to login_path, alert: e.message
  end

  def failure
    redirect_to login_path, alert: "Sign-in failed: #{params[:message].to_s.humanize}"
  end

  def destroy
    reset_session
    redirect_to login_path, notice: 'Signed out.'
  end

  private

  def local_credentials_match?(config)
    username_ok = ActiveSupport::SecurityUtils.secure_compare(params[:username].to_s, config.local_admin_username)
    # Always check the password, so a wrong username takes as long as a wrong password.
    password_ok = BCrypt::Password.new(config.local_admin_password_hash).is_password?(params[:password].to_s)
    username_ok && password_ok
  end
end

# Base for the web UI: session sign-in, then the shared authorization rules.
class ApplicationController < ActionController::Base
  include Authorization

  before_action :require_sign_in

  helper_method :current_user

  rescue_from Authorization::Forbidden do |error|
    redirect_back_or_to root_path, alert: error.message
  end

  rescue_from ActiveRecord::RecordNotFound do
    render plain: 'Not found', status: :not_found
  end

  rescue_from Leases::Allocator::Error, ActionController::BadRequest do |error|
    redirect_back_or_to root_path, alert: error.message
  end

  private

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = session[:user_id] && User.find_by(id: session[:user_id])
  end

  def sign_in(user)
    reset_session
    session[:user_id] = user.id
    @current_user = user
  end

  def require_sign_in
    redirect_to login_path unless current_user
  end
end

# Admins only: everyone who can own leases.
class UsersController < ApplicationController
  before_action :require_admin!

  def index
    @users = User.ordered
    @lease_counts = Lease.live.group(:user_id).count
  end

  def show
    @user = User.find(params.expect(:id))
    @leases = @user.leases.ordered
    @api_keys = @user.api_keys.ordered
  end

  def new
    @user = User.new
  end

  def create
    @user = User.new(params.expect(user: %i[email username name]))
    if @user.save
      redirect_to @user, notice: 'User added.'
    else
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    user = User.find(params.expect(:id))
    if user == current_user || user.local?
      redirect_to user, alert: "You can't delete yourself or the local account."
    else
      user.destroy!
      redirect_to users_path, notice: "Deleted #{user.display_name} and their leases and keys."
    end
  end
end

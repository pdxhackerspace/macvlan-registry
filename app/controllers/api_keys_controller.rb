class ApiKeysController < ApplicationController
  def index
    @api_keys = visible_api_keys.includes(:user).ordered
  end

  def new
    @api_key = ApiKey.new
    @users = User.ordered if admin?
  end

  # Shows the token once. The response must not be cached anywhere.
  def create
    @api_key = owner_for(api_key_params[:owner]).api_keys.new(api_key_params.except(:owner))
    if @api_key.save
      response.headers['Cache-Control'] = 'no-store'
      render :created
    else
      @users = User.ordered if admin?
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    key = visible_api_keys.find(params.expect(:id))
    key.revoke!
    redirect_to api_keys_path, notice: "Revoked #{key.name}."
  end

  private

  def api_key_params
    params.expect(api_key: %i[name read_only expires_at owner])
  end
end

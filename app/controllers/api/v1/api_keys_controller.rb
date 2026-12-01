module Api
  module V1
    # API keys, managed through the API. The token appears only in the
    # response to POST; DELETE revokes a key (it stays listed, as revoked).
    class ApiKeysController < BaseController
      before_action :set_api_key, only: %i[show update destroy]

      def index
        keys = visible_api_keys.includes(:user).ordered
        keys = keys.usable unless ActiveModel::Type::Boolean.new.cast(params[:include_revoked])
        render json: { api_keys: keys.map { |key| ApiKeySerializer.call(key) } }
      end

      def show
        render json: { api_key: ApiKeySerializer.call(@api_key) }
      end

      def create
        key = owner_for(params[:owner]).api_keys.create!(params.permit(:name, :read_only, :expires_at))
        response.headers['Cache-Control'] = 'no-store'
        render json: { api_key: ApiKeySerializer.call(key).merge(token: key.token) }, status: :created
      end

      def update
        @api_key.update!(params.permit(:name))
        render json: { api_key: ApiKeySerializer.call(@api_key) }
      end

      def destroy
        @api_key.revoke!
        head :no_content
      end

      private

      def set_api_key
        @api_key = visible_api_keys.find(params.expect(:id))
      end
    end
  end
end

module Api
  module V1
    class UsersController < BaseController
      before_action :require_admin!, except: :me

      def me
        render json: { user: UserSerializer.call(current_user), api_key: ApiKeySerializer.call(current_api_key) }
      end

      def index
        render json: { users: User.ordered.map { |user| UserSerializer.call(user) } }
      end

      def show
        render json: { user: UserSerializer.call(User.find(params.expect(:id))) }
      end

      def create
        user = User.create!(params.permit(:email, :username, :name))
        render json: { user: UserSerializer.call(user) }, status: :created
      end

      def destroy
        user = User.find(params.expect(:id))
        if user == current_user || user.local?
          raise Authorization::Forbidden,
                "Can't delete yourself or the local account"
        end

        user.destroy!
        head :no_content
      end
    end
  end
end

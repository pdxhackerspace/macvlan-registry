module Api
  module V1
    # Base for the JSON API: `Authorization: Bearer <API key>`, then the same
    # authorization rules as the web UI. Errors are {"error": {"code", "message"}}.
    class BaseController < ActionController::API
      include Authorization

      before_action :authenticate!
      before_action :enforce_read_only!

      rescue_from Authorization::Forbidden do |e|
        render_error(:forbidden, 'forbidden', e.message)
      end
      rescue_from ActiveRecord::RecordNotFound do
        render_error(:not_found, 'not_found', 'Not found')
      end
      rescue_from ActiveRecord::RecordInvalid do |e|
        render_error(:unprocessable_content, 'invalid', e.record.errors.full_messages.to_sentence,
                     details: e.record.errors.to_hash)
      end
      rescue_from ActiveRecord::RecordNotUnique do
        render_error(:conflict, 'conflict', 'That conflicts with an existing record; try again')
      end
      rescue_from Leases::Allocator::Error do |e|
        render_error(:conflict, e.code, e.message)
      end
      rescue_from ActionController::ParameterMissing, ActionController::BadRequest do |e|
        render_error(:bad_request, 'bad_request', e.message)
      end

      private

      attr_reader :current_user, :current_api_key

      def authenticate!
        token = request.authorization.to_s[/\ABearer\s+(\S+)\z/i, 1]
        @current_api_key = ApiKey.authenticate(token)
        @current_user = @current_api_key&.user
        return if @current_user

        response.headers['WWW-Authenticate'] = 'Bearer realm="macvlan-registry"'
        render_error(:unauthorized, 'unauthorized', 'A valid API key is required')
      end

      def enforce_read_only!
        return unless current_api_key&.read_only? && !request.get?

        render_error(:forbidden, 'read_only', 'This API key is read-only')
      end

      def render_error(status, code, message, details: nil)
        error = { code: code, message: message }
        error[:details] = details if details
        render json: { error: error }, status: status
      end
    end
  end
end

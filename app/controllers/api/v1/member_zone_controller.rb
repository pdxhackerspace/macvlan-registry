module Api
  module V1
    # MemberZone's credential provider protocol, spoken over HTTP so the shell
    # script MemberZone runs (scripts/member-zone/macvlan-registry) only has to
    # pass JSON through. Each action takes the protocol's stdin JSON as the
    # request body and answers with exactly the protocol's stdout JSON.
    # Protocol: https://github.com/pdxhackerspace/member-zone/blob/main/docs/credentials.md
    #
    # Needs an admin key: it creates leases for any member.
    class MemberZoneController < BaseController
      before_action :require_admin!

      def health
        usage = Leases::Usage.new(AppConfig.current.pool)
        render json: { ok: usage.free.positive?, message: "#{usage.free} of #{usage.size} addresses free" }
      end

      def issue
        render json: MemberZone::Issue.call(protocol_input, api_key: current_api_key)
      rescue MemberZone::Issue::Error => e
        render_error(:unprocessable_content, 'invalid', e.message)
      end

      # Revoking expires the lease rather than deleting it, so its address
      # stays reserved for LEASE_REUSE_GRACE_DAYS in case a container is still
      # using it. Revoking something already gone succeeds, as the protocol asks.
      def revoke
        lease&.expire!
        render json: { ok: true }
      end

      def pause = change_lease(&:pause!)
      def resume = change_lease(&:resume!)

      private

      def protocol_input
        JSON.parse(request.raw_post.presence || '{}')
      rescue JSON::ParserError
        raise ActionController::BadRequest, 'The request body is not JSON'
      end

      def lease
        external_id = protocol_input['external_id'].to_s
        raise ActionController::BadRequest, 'external_id is required' if external_id.empty?

        Lease.find_by(id: external_id)
      end

      def change_lease
        yield(lease || raise(ActiveRecord::RecordNotFound))
        render json: { ok: true }
      end
    end
  end
end

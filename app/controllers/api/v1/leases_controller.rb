module Api
  module V1
    class LeasesController < BaseController
      before_action :set_lease, except: %i[index create]

      def index
        leases = visible_leases.includes(:user).in_state(params[:state]).ordered
        if params[:owner].present?
          require_admin!
          leases = leases.where(user: User.lookup(params[:owner]) || raise(ActiveRecord::RecordNotFound))
        end
        render json: { leases: leases.map { |lease| LeaseSerializer.call(lease) } }
      end

      def show
        render json: { lease: LeaseSerializer.call(@lease) }
      end

      # Idempotent on request_id: repeating a create returns the lease it made.
      def create
        existing = existing_for_request_id
        return render json: { lease: LeaseSerializer.call(existing) }, status: :ok if existing

        lease = allocate_lease(create_params, api_key: current_api_key)
        render json: { lease: LeaseSerializer.call(lease) }, status: :created
      end

      # mac_address absent keeps the MAC (it follows the address if it was the
      # default); empty or null resets it to the default for the address.
      def update
        mac = params.key?(:mac_address) ? params[:mac_address].presence || Leases::Allocator::DEFAULT_MAC : nil
        reassign_lease(@lease, params.permit(:name, :hostname, :note, :ipv4_address), mac_address: mac)
        render json: { lease: LeaseSerializer.call(@lease) }
      end

      def destroy
        @lease.destroy!
        head :no_content
      end

      def pause = lifecycle(&:pause!)
      def resume = lifecycle(&:resume!)
      def expire = lifecycle(&:expire!)

      def renew
        months = months_option(params)
        lifecycle { |lease| months ? lease.renew!(months) : lease.renew! }
      end

      private

      def set_lease
        @lease = visible_leases.find(params.expect(:id))
      end

      def lifecycle
        yield @lease
        render json: { lease: LeaseSerializer.call(@lease) }
      end

      def create_params
        params.permit(:name, :hostname, :note, :request_id, :owner, :ipv4_address, :mac_address, :months)
      end

      def existing_for_request_id
        return nil if params[:request_id].blank?

        lease = Lease.find_by(request_id: params[:request_id].to_s)
        return nil unless lease
        raise Leases::Allocator::Error, 'request_id was already used' unless visible_leases.exists?(lease.id)

        lease
      end
    end
  end
end

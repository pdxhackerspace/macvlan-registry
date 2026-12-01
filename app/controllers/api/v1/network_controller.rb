module Api
  module V1
    class NetworkController < BaseController
      def show
        pool = AppConfig.current.pool
        network = pool.to_h.slice(:network, :netmask, :prefix, :gateway)
        network = pool.to_h.merge(usage: Leases::Usage.new(pool).to_h) if admin?
        render json: { network: network }
      end
    end
  end
end

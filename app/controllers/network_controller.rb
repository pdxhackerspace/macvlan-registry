# The network settings a container needs; pool usage for admins.
class NetworkController < ApplicationController
  def show
    @pool = AppConfig.current.pool
    @usage = Leases::Usage.new(@pool) if admin?
  end
end

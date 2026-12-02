# Who may see and change what. Shared by the web UI and the API, so the rules
# cannot drift between them. Admins see and manage everything; everyone else
# sees only their own leases and API keys. Every lookup goes through
# visible_leases / visible_api_keys, so someone else's record is a 404, not a 403.
module Authorization
  extend ActiveSupport::Concern

  class Forbidden < StandardError; end

  included do
    helper_method :admin? if respond_to?(:helper_method)
  end

  private

  def admin? = current_user&.admin? || false

  def require_admin!
    raise Forbidden, 'Only admins can do that' unless admin?
  end

  def visible_leases = admin? ? Lease.all : current_user.leases
  def visible_api_keys = admin? ? ApiKey.all : current_user.api_keys

  # The owner of a new lease or key. Admins may name anyone (id, email or
  # username); everyone else may only name themselves, or nobody.
  def owner_for(identifier)
    return current_user if identifier.blank?

    owner = User.lookup(identifier)
    return owner if owner == current_user

    raise Forbidden, 'Only admins can create records for other users' unless admin?
    raise ActiveRecord::RecordNotFound, "No user #{identifier}" unless owner

    owner
  end

  # Admin-only lease options; anyone else naming one is refused rather than ignored.
  def admin_option(params, key)
    value = params[key].presence
    raise Forbidden, "Only admins can set #{key}" if value && !admin?

    value
  end

  def months_option(params)
    value = admin_option(params, :months)
    return nil if value.nil?

    months = Integer(value.to_s, 10)
    raise ArgumentError unless months.between?(1, 120)

    months
  rescue ArgumentError
    raise ActionController::BadRequest, 'months must be a whole number from 1 to 120'
  end

  # Changes a lease's details, and its address (admins) or MAC (anyone who can
  # see it). mac_address: as Leases::Allocator.reassign takes it.
  def reassign_lease(lease, params, mac_address:)
    Leases::Allocator.reassign(
      lease,
      ipv4_address: admin_option(params, :ipv4_address),
      mac_address: mac_address,
      attributes: params.slice(:name, :hostname, :note).to_h.symbolize_keys
    )
  end

  def allocate_lease(params, api_key: nil)
    Leases::Allocator.call(
      owner: owner_for(params[:owner]),
      attributes: params.slice(:name, :hostname, :note, :request_id).to_h.symbolize_keys.merge(api_key: api_key),
      requested_address: admin_option(params, :ipv4_address),
      requested_mac: params[:mac_address],
      months: months_option(params),
      enforce_quota: !admin?
    )
  end
end

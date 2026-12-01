class LeasesController < ApplicationController
  before_action :set_lease, except: %i[index new create]

  def index
    @state = params[:state].presence_in(Lease::STATES) # rubocop:disable Rails/StrongParametersExpect -- optional filter
    @leases = visible_leases.includes(:user).in_state(@state).ordered
    @owner = admin? && params[:owner].present? ? User.lookup(params[:owner]) : nil
    @leases = @leases.where(user: @owner) if @owner
  end

  def show; end

  def new
    @lease = Lease.new
    @users = User.ordered if admin?
  end

  def edit; end

  def create
    lease = allocate_lease(lease_params)
    redirect_to lease, notice: "Leased #{lease.ipv4} / #{lease.mac}."
  rescue ActiveRecord::RecordInvalid => e
    @lease = e.record
    @users = User.ordered if admin?
    flash.now[:alert] = e.record.errors.full_messages.to_sentence
    render :new, status: :unprocessable_content
  end

  def update
    if @lease.update(lease_params.slice(:name, :hostname, :note))
      redirect_to @lease, notice: 'Saved.'
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @lease.destroy!
    redirect_to leases_path, notice: "Deleted; #{@lease.ipv4} is free again."
  end

  def pause
    @lease.pause!
    redirect_to @lease, notice: 'Paused.'
  end

  def resume
    @lease.resume!
    redirect_to @lease, notice: 'Resumed.'
  end

  def renew
    months = months_option(params)
    months ? @lease.renew!(months) : @lease.renew!
    redirect_to @lease, notice: "Renewed until #{@lease.expires_at.to_date}."
  end

  def expire
    @lease.expire!
    redirect_to @lease, notice: 'Expired.'
  end

  private

  def set_lease
    @lease = visible_leases.find(params.expect(:id))
  end

  def lease_params
    params.expect(lease: %i[name hostname note owner ipv4_address months])
  end
end

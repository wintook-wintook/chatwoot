# frozen_string_literal: true

# Plan-Agenda-Citas — Agenda › Tipos de cita (base) y lo del módulo «Agenda avanzada» (horarios por persona, recursos).
#
#   GET    /appointment_types          tipos (con quién atiende), recursos, horarios, si hay módulo y si puede editar
#   POST   /appointment_types          { appointment_type: {…, hosts: [{ user_id, catalog_item_ids, weight }]} }
#   PATCH  /appointment_types/:id      · DELETE /appointment_types/:id (con citas: se desactiva)
#   POST   /appointment_types/import   crea los tipos desde la configuración de citas de cada agente y se los asigna
#   GET    /appointment_types/:id/slots?from=&services[]=&user_id=   horarios libres (Booking::Engine), para probar
#   PUT    /appointment_types/schedules  { schedules: [{ user_id, weekly, exceptions }] }   (módulo)
#   PUT    /appointment_types/resources  { resources: [{ id?, name, kind, active }] }       (módulo)
class Api::V1::Accounts::AppointmentTypesController < Api::V1::Accounts::BaseController
  TYPE_FIELDS = [:name, :description, :color, :active, :duration_mode, :minutes, :modality, :location, :assignment,
                 :customer_chooses, :policy, :public, :position, { catalog_item_ids: [], resource_ids: [], reminder: %i[on hours_before],
                                                                   rules: %i[buffer_before buffer_after min_notice_minutes max_days_ahead
                                                                             max_per_day slot_step_minutes confirm no_show_offer
                                                                             video_link video_url],
                                                                   deposit: %i[on mode value payment_url instructions hold_hours] }].freeze

  before_action :check_read
  before_action :check_write, except: %i[index slots book report mark]
  before_action :check_module, only: %i[schedules resources]
  before_action :set_type, only: %i[update destroy slots]

  def index
    render json: { appointment_types: scope.ordered.includes(:appointment_type_hosts).map { |t| type_json(t) },
                   resources: BookingResource.where(account_id: Current.account.id).order(:name).as_json(only: %i[id name kind active]),
                   schedules: BookingSchedule.where(account_id: Current.account.id).where.not(user_id: nil)
                                             .as_json(only: %i[user_id weekly exceptions]),
                   pro: pro?, can_edit: writable?,
                   # Quién tiene Google conectado (la liga de Meet sale de su calendario: Booking::VideoLink).
                   google_user_ids: UserCalendarIntegration.where(account_id: Current.account.id).pluck(:user_id) }
  end

  def create
    type = scope.new(type_params.merge(position: scope.maximum(:position).to_i + 1))
    AppointmentType.transaction do
      type.save!
      save_hosts(type)
    end
    render json: { appointment_type: type_json(type.reload) }, status: :created
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end

  def update
    AppointmentType.transaction do
      @type.update!(type_params)
      save_hosts(@type) if params[:appointment_type].key?(:hosts)
    end
    render json: { appointment_type: type_json(@type.reload) }
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end

  def destroy
    @type.case_meetings.exists? ? @type.update!(active: false) : @type.destroy!
    head :ok
  end

  def import
    render json: { created: Booking::Import.new(Current.account).call }
  end

  def slots
    from = params[:from].present? ? Time.zone.parse(params[:from].to_s) : Time.current
    engine = Booking::Engine.new(@type)
    render json: { slots: engine.slots(from: from, services: Array(params[:services]).map(&:to_i), user_id: params[:user_id].presence&.to_i,
                                       limit: 12) }
  end

  # Agendar desde la pantalla (la Agenda a mano) con las reglas del tipo.
  def book
    type = scope.active.find(params[:appointment_type_id])
    meeting = Booking::Engine.new(type).book(starts_at: Time.zone.parse(params[:starts_at].to_s),
                                             contact: Current.account.contacts.find(params[:contact_id]), **book_options)
    render json: { meeting_id: meeting.id, starts_at: meeting.starts_at, organizer: meeting.organizer&.name }
  rescue Booking::Engine::Unavailable => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # «Pagó el anticipo» / «Confirmó» de una cita con tipo (Agenda avanzada › Reportes).
  def mark
    meeting = CaseMeeting.where(account_id: Current.account.id).where.not(appointment_type_id: nil).find(params[:meeting_id])
    changes = {}
    changes[:deposit_status] = 'paid' if params[:deposit] == 'paid' && meeting.deposit_status == 'pending'
    changes[:confirmation_status] = 'confirmed' if params[:confirmation] == 'confirmed'
    meeting.update_columns(changes) if changes.any? # rubocop:disable Rails/SkipsModelValidations
    head :ok
  end

  # Ocupación, citas por agente y faltas (Agenda avanzada).
  def report
    return check_module unless pro?

    render json: Booking::Report.new(Current.account, days: (params[:days].presence || 30).to_i.clamp(7, 365)).call
  end

  # Los tramos son listas de listas ([["09:00","14:00"]]) y permit las tiraba sin avisar (se guardaba vacío,
  # 2026-12-09): se pasan tal cual y BookingSchedule#normalize valida días, formato HH:MM y orden.
  def schedules
    rows = Array(params[:schedules]).map { |row| row.to_unsafe_h.slice('user_id', 'weekly', 'exceptions') }
    rows.each do |row|
      user = Current.account.users.find(row['user_id'])
      BookingSchedule.find_or_initialize_by(account_id: Current.account.id, user_id: user.id)
                     .update!(weekly: row['weekly'].to_h, exceptions: Array(row['exceptions']))
    end
    head :ok
  end

  def resources
    keep = Array(params[:resources]).map { |row| save_resource(row.permit(:id, :name, :kind, :active)).id }
    BookingResource.where(account_id: Current.account.id).where.not(id: keep).find_each do |r|
      r.case_meetings.exists? ? r.update!(active: false) : r.destroy!
    end
    head :ok
  end

  private

  def scope = AppointmentType.where(account_id: Current.account.id)

  def set_type
    @type = scope.find(params[:id])
  end

  def type_params = params.require(:appointment_type).permit(*TYPE_FIELDS)

  def book_options
    { services: Array(params[:services]).map(&:to_i), user_id: params[:user_id].presence&.to_i, source: 'agenda', notes: params[:notes] }
  end

  def save_resource(row)
    resource = BookingResource.find_or_initialize_by(account_id: Current.account.id, id: row[:id].presence)
    resource.update!(row.except(:id))
    resource
  end

  def save_hosts(type)
    rows = Array(params[:appointment_type][:hosts]).map { |h| h.permit(:user_id, :weight, catalog_item_ids: []) }
    ids = rows.map { |h| h[:user_id].to_i } & Current.account.users.ids
    type.appointment_type_hosts.where.not(user_id: ids).destroy_all
    rows.select { |h| ids.include?(h[:user_id].to_i) }.each { |h| save_host(type, h) }
  end

  def save_host(type, row)
    host = type.appointment_type_hosts.find_or_initialize_by(user_id: row[:user_id].to_i)
    host.update!(weight: (row[:weight].presence || 1).to_i.clamp(1, 10), catalog_item_ids: Array(row[:catalog_item_ids]))
  end

  def type_json(type)
    type.as_json(except: %i[account_id created_at updated_at]).merge(
      hosts: type.appointment_type_hosts.map { |h| h.as_json(only: %i[user_id catalog_item_ids weight]) },
      public_path: type.public_path
    )
  end

  def pro? = Current.account.capability?(:booking_pro)

  def writable? = access_grant.admin? || access_grant.level(:agenda) == 'all'

  def check_read
    render_access_denied if access_grant.distributor?
  end

  def check_write
    render_access_denied unless writable?
  end

  def check_module
    render json: { error: 'Esto es del módulo Agenda avanzada.' }, status: :forbidden unless pro?
  end
end

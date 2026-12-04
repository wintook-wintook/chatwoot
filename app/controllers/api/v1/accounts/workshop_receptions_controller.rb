# Plan-Servicio-Taller-Equipos T2 — Servicio › Taller › Recibir equipo (Workshop::Reception).
#
#   POST /workshop_receptions   multipart o JSON: contact_id | contact{name, phone_number, email}, customer_asset_id |
#                               asset{equipment_type_id, identifier, name, brand, model, fields{}}, meter_value,
#                               answers{}, reported_fault, promised_at, assignee_id, signature, signed_by, photos[]
#   → { case_ticket_id, folio, warnings: [] }
class Api::V1::Accounts::WorkshopReceptionsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability :workshop
  before_action :check_access

  def create
    result = Workshop::Reception.new(Current.account, current_user, reception_params).call
    order = result[:order]
    render json: { case_ticket_id: order.id, folio: order.folio, warnings: result[:warnings] }, status: :created
  rescue Workshop::Reception::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end

  private

  def check_access
    render_access_denied unless access_grant.writable?(:service)
  end

  PERMITTED = [:contact_id, :customer_asset_id, :meter_value, :reported_fault, :promised_at, :assignee_id, :signature, :signed_by,
               { contact: %i[name phone_number email], asset: [:equipment_type_id, :identifier, :name, :brand, :model, { fields: {} }],
                 answers: {} }].freeze
  JSON_PARAMS = %w[answers asset contact].freeze

  def reception_params
    data = params.permit(*PERMITTED).to_h
    JSON_PARAMS.each { |key| data[key] = parse_json(params[key]) if params[key].is_a?(String) }
    data.merge('photos' => Array(params[:photos]).select { |file| file.respond_to?(:read) })
  end

  # Con fotos llega como multipart: los objetos vienen como texto JSON.
  def parse_json(text)
    JSON.parse(text.to_s)
  rescue JSON::ParserError
    {}
  end
end

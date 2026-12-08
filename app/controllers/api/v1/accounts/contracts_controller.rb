# Plan-Contratos R1 — contratos (servicios recurrentes) de los clientes.
#
#   GET   /contracts               ?contact_id= | ?q= &state= &contract_type_id= &ending=this_month &page=
#   POST  /contracts               PATCH /contracts/:id
#   POST  /contracts/:id/register_payment   el cobro del periodo avanza un periodo
#   POST  /contracts/:id/renew               un plazo más
#   POST  /contracts/:id/cancel  (reason)    POST /contracts/:id/reactivate
#   GET   /contracts/template      CSV con las columnas para importar
#   POST  /contracts/import        CSV (file)
#
# Lo ven Clientes o Ventas (con «solo lo suyo», los de sus contactos); lo cambian con
# «Todo» o «Solo lo suyo» en cualquiera de las dos.
# 2026-12-07: desde la organización sin contacto (es de la empresa; con «solo lo suyo», si ve la organización); al
# editar se cambia o quita el contacto, solo por uno de la organización.
class Api::V1::Accounts::ContractsController < Api::V1::Accounts::BaseController
  require 'csv'

  PER_PAGE = 50
  FIELDS = %i[contact_id organization_id contract_type_id catalog_item_id customer_asset_id assignee_id title quantity price currency
              price_from_catalog every unit starts_on next_charge_on term_months auto_renew status notes].freeze

  before_action :check_read_access
  before_action :check_write_access, except: %i[index template]
  before_action :set_contract, only: %i[update register_payment renew cancel reactivate]

  def index
    contracts = filtered.includes(:contact, :organization, :contract_type, :assignee, :customer_asset).ordered
    page = [params[:page].to_i, 1].max
    render json: {
      contracts: contracts.offset((page - 1) * PER_PAGE).limit(PER_PAGE).map { |contract| contract_json(contract) },
      meta: { count: contracts.count, page: page, per_page: PER_PAGE, counts: state_counts, ending_this_month: ending_this_month }
    }
  end

  def create
    contract = Current.account.contracts.new(contract_params)
    return render_access_denied unless visible_client?(contract)

    contract.save ? render(json: { contract: contract_json(contract) }, status: :created) : render_errors(contract)
  end

  def update
    attrs = contract_params.except(:contact_id, :organization_id)
    return render_errors_message(I18n.t('client_records.errors.contact_not_ours')) unless contact_change(attrs)

    @contract.update(attrs) ? render_contract : render_errors(@contract)
  end

  def register_payment
    @contract.register_payment!
    render_contract
  end

  def renew
    return render_errors_message(I18n.t('contracts.errors.no_term')) unless @contract.renew!

    render_contract
  end

  def cancel
    @contract.cancel!(params[:reason])
    render_contract
  end

  def reactivate
    @contract.reactivate!
    render_contract
  end

  def template
    send_data Contracts::CsvImport::COLUMNS.to_csv, filename: 'contratos.csv', type: 'text/csv'
  end

  def import
    return render_errors_message(I18n.t('contracts.import.no_file')) if params[:file].blank?

    rows = CSV.parse(params[:file].read.force_encoding('UTF-8').delete_prefix('﻿'), headers: true)
    render json: Contracts::CsvImport.new(account: Current.account, contacts: visible_contacts).call(rows)
  rescue CSV::MalformedCSVError => e
    render_errors_message(e.message)
  end

  private

  def visible_contacts
    access_grant.contacts(Current.account.contacts)
  end

  # Del contacto: si lo ve. De la organización sin contacto: si ve la organización.
  def visible_client?(contract)
    return visible_contacts.exists?(id: contract.contact_id) if contract.contact_id

    contract.organization_id.present? && visible_organizations.exists?(id: contract.organization_id)
  end

  def visible_organizations = Organizations::Visible.scope(Current.account, access_grant, Current.user)

  def scope
    contracts = Current.account.contracts
    contracts.where(contact_id: visible_contacts.select(:id))
             .or(contracts.where(contact_id: nil, organization_id: visible_organizations.select(:id)))
  end

  # Cambiar el contacto: a uno de la organización del contrato, o «ninguno» si es de una organización.
  def contact_change(attrs)
    return true unless params[:contract]&.key?(:contact_id)

    change = ClientRecords::ContactChange.new(@contract, params[:contract][:contact_id]).call
    change && attrs.merge!(change)
  end

  def filtered
    contracts = filtered_without_state.in_state(params[:state])
    params[:ending] == 'this_month' ? ending_scope(contracts) : contracts
  end

  # «Vence este mes» (F1.1 Renovaciones): los activos cuyo plazo termina este mes, cuántos y cuánto suman.
  def ending_scope(contracts)
    contracts.active.where(ends_on: Date.current.all_month)
  end

  def ending_this_month
    contracts = ending_scope(filtered_without_state)
    { count: contracts.count, amount: (contracts.sum('contracts.quantity * contracts.price').to_f if amounts_visible?) }
  end

  def search(contracts, term)
    like = "%#{ActiveRecord::Base.sanitize_sql_like(term.to_s.strip)}%"
    contracts.left_joins(:contact, :organization)
             .where('contracts.title ILIKE :q OR contacts.name ILIKE :q OR contacts.email ILIKE :q ' \
                    'OR contacts.phone_number ILIKE :q OR organizations.name ILIKE :q', q: like)
  end

  # Cuántos hay en cada estado (con los mismos filtros, sin el de estado): las pestañas.
  def state_counts
    base = filtered_without_state
    Contract::STATES.index_with { |state| base.in_state(state).count }
  end

  def filtered_without_state
    contracts = scope
    contracts = contracts.where(contact_id: params[:contact_id]) if params[:contact_id].present?
    contracts = contracts.where(organization_id: params[:organization_id]) if params[:organization_id].present?
    contracts = contracts.where(contract_type_id: params[:contract_type_id]) if params[:contract_type_id].present?
    params[:q].present? ? search(contracts, params[:q]) : contracts
  end

  def set_contract
    @contract = scope.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: I18n.t('contracts.errors.not_found') }, status: :not_found
  end

  def contract_params
    permitted = params.require(:contract).permit(*FIELDS, included: %i[kind amount period])
    attributes = params[:contract][:custom_attributes]
    permitted[:custom_attributes] = attributes.permit!.to_h if attributes.respond_to?(:permit!)
    amounts_visible? ? permitted : permitted.except(:price, :price_from_catalog)
  end

  # Sin «Ver montos» el contrato se ve y se cambia, pero sin el precio (ni de dónde sale).
  def amounts_visible?
    access_grant.can?(:see_amounts)
  end

  def check_read_access
    render_access_denied unless access_grant.allowed?(:clients) || access_grant.allowed?(:sales)
  end

  def check_write_access
    render_access_denied unless access_grant.writable?(:clients) || access_grant.writable?(:sales)
  end

  def render_contract
    render json: { contract: contract_json(@contract.reload) }
  end

  def render_errors(record)
    render_errors_message(record.errors.full_messages.join(', '))
  end

  def render_errors_message(message)
    render json: { error: message }, status: :unprocessable_entity
  end

  def contract_json(contract)
    contract.slice(:id, :contact_id, :organization_id, :contract_type_id, :catalog_item_id, :customer_asset_id, :assignee_id, :title,
                   :currency, :every, :unit, :starts_on, :next_charge_on, :last_paid_on, :term_months, :ends_on,
                   :auto_renew, :status, :cancelled_on, :cancel_reason, :custom_attributes, :notes,
                   :price_from_catalog)
            .merge(quantity: contract.quantity.to_f, price: (contract.price.to_f if amounts_visible?),
                   amount: (contract.amount.to_f if amounts_visible?), state: contract.state, links: links_json(contract),
                   notice_days: contract.notice_days, included: contract.included_plan,
                   own_included: Contracts::Included.normalize(contract.included), renewal: renewal_json(contract),
                   included_usage: included_usage(contract))
  end

  # F1.1: lo que ya se hizo para renovarlo (avisos, oportunidad y cotización).
  def renewal_json(contract)
    contract.renewal.to_h.slice('ends_on', 'notified', 'ticket_id', 'quote_id', 'sent', 'renewed_at').presence
  end

  # F1.2: el saldo del periodo (solo con la capacidad prendida).
  def included_usage(contract)
    return unless included_on? && contract.included_plan

    Contracts::Included.new(contract).usage
  end

  def included_on? = @included_on.nil? ? (@included_on = Current.account.capability?(:included)) : @included_on

  def links_json(contract)
    {
      contact: contract.contact&.slice(:id, :name, :email, :phone_number),
      organization: contract.organization&.slice(:id, :name),
      contract_type: contract.contract_type&.slice(:id, :name, :color),
      assignee: contract.assignee&.slice(:id, :name),
      customer_asset: contract.customer_asset&.slice(:id, :name)
    }
  end
end

# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores §8 — con la capacidad apagada en Ajustes › Tu empresa, el servidor no la deja usar.
RSpec.describe 'Capacidad apagada' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }
  let(:base) { "/api/v1/accounts/#{account.id}" }

  def turn_off(*keys)
    account.update!(custom_attributes: { 'kontrolya' => { 'capabilities' => keys.index_with(false) } })
  end

  it 'tipos de equipo (Taller): no se crean, pero la lista que comparten otras pantallas sí sale' do
    turn_off('equipment', 'workshop')
    post "#{base}/equipment_types", params: { equipment_type: { name: 'Auto' } }, headers: headers, as: :json
    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body).to include('capability' => 'equipment')

    get "#{base}/equipment_types", headers: headers, as: :json
    expect(response).to have_http_status(:ok)
  end

  # 2026-12-03: Servicio en campo, Mantenimientos programados y Portal de servicio son de base; no se apagan.
  it 'lo de base no se apaga aunque haya quedado guardado apagado' do
    turn_off('field', 'maintenance', 'portals')
    get "#{base}/field_dispatch", headers: headers, as: :json
    expect(response).to have_http_status(:ok)

    post "#{base}/maintenance_plans", params: { maintenance_plan: { title: 'x' } }, headers: headers, as: :json
    expect(response).not_to have_http_status(:forbidden)

    ticket = CaseTicket.create!(account: account, title: 'Falla', contact: create(:contact, account: account))
    token = ticket.ensure_report_token!
    expect(Field::Messages.portal_url(ticket.reload)).to end_with("/servicio/#{token}")
  end
end

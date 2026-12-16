# frozen_string_literal: true

require 'rails_helper'

# Academia Kontrolya — «Mi capacitación»: cada quien ve y mueve solo su avance.
RSpec.describe 'Academia (Mi capacitación)' do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other) { create(:user, account: account, role: :agent) }
  let(:base) { "/api/v1/accounts/#{account.id}/academy" }

  def as(user) = { headers: user.create_new_auth_token, as: :json }

  it 'lista sus módulos y lee la guía de una lección' do
    get base, **as(agent)
    expect(response).to have_http_status(:success)
    expect(response.parsed_body['modules'].pluck('key')).to include('conversaciones', 'casos')

    get "#{base}/guides/conversaciones", **as(agent)
    expect(response.parsed_body['content']).to include('Nota privada')
  end

  it '«Leer» deja la lección leída y «Revisar» un ejercicio responde si lo encontró' do
    post "#{base}/steps/conversaciones/leer/start", **as(agent)
    expect(response.parsed_body.dig('step', 'status')).to eq('done')

    post "#{base}/steps/contactos/practica/check", **as(agent)
    expect(response.parsed_body).to include('found' => false)

    post "#{base}/practice", **as(agent)
    expect(response.parsed_body.dig('practice', 'contact_id')).to be_present

    post "#{base}/steps/contactos/practica/check", **as(agent)
    expect(response.parsed_body).to include('found' => true)
  end

  it 'el avance y la práctica son de cada quien' do
    post "#{base}/practice", **as(agent)
    post "#{base}/steps/conversaciones/leer/start", **as(agent)

    get base, **as(other)
    body = response.parsed_body
    expect(body['done']).to eq(0)
    expect(body.dig('practice', 'contact_id')).to be_nil
  end

  it 'borrar la práctica' do
    post "#{base}/practice", **as(agent)
    contact_id = response.parsed_body.dig('practice', 'contact_id')

    delete "#{base}/practice", **as(agent)
    expect(response.parsed_body.dig('practice', 'contact_id')).to be_nil
    expect(Contact.exists?(contact_id)).to be(false)
  end

  it '«Configura tu cuenta» es de administradores y lo que acepta uno vale para todos' do
    admin = create(:user, account: account, role: :administrator)
    admin2 = create(:user, account: account, role: :administrator)

    get base, **as(agent)
    expect(response.parsed_body['modules'].pluck('key')).not_to include('cuenta', 'bienvenida')
    post "#{base}/steps/cuenta/etapas/confirm", **as(agent)
    expect(response).to have_http_status(:not_found)

    post "#{base}/steps/cuenta/etapas/confirm", **as(admin)
    expect(response.parsed_body['step']).to include('status' => 'done', 'confirmed_by' => admin.name)

    get base, **as(admin2)
    etapas = response.parsed_body['modules'].find { |m| m['key'] == 'cuenta' }['steps'].find { |s| s['key'] == 'etapas' }
    expect(etapas).to include('status' => 'done', 'confirmed_by' => admin.name)

    post "#{base}/steps/cuenta/etapas/confirm", params: { undo: true }, **as(admin2)
    expect(response.parsed_body.dig('step', 'status')).not_to eq('done')
  end

  it 'un paso que no existe da 404' do
    post "#{base}/steps/contactos/inventado/check", **as(agent)
    expect(response).to have_http_status(:not_found)
  end

  it 'la lección trae solo sus secciones y el objetivo diario se guarda (2026-12-16)' do
    get "#{base}/steps/conversaciones/leer/lesson", **as(agent)
    expect(response.parsed_body).to include('title' => 'Cómo se atiende una conversación', 'guide_title' => 'Conversaciones')
    expect(response.parsed_body['content']).not_to include('### Llamar por WhatsApp')

    patch "#{base}/goal", params: { minutes: 60, tz: 'America/Mexico_City' }, **as(agent)
    expect(response.parsed_body['goal']).to include('minutes' => 60, 'chosen' => true)
    expect(agent.reload.ui_settings['academy_goal_minutes']).to eq(60)

    patch "#{base}/goal", params: { minutes: 7 }, **as(agent)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'Novedades: el globito, «Ya lo vi» y «Marcar todas»; las correcciones no le llegan a quien no es Administrador' do
    account.update!(created_at: 1.month.ago)
    get "#{base}/news", **as(agent)
    body = response.parsed_body
    expect(body['version']).to eq(Academy::Versions.current.version)
    expect(body['pending']).to be_positive
    expect(body['versions'].first['corrections']).to eq([])

    post "#{base}/steps/kontrolya/capacitacion/seen", **as(agent)
    expect(response.parsed_body['pending']).to eq(body['pending'] - 1)

    post "#{base}/steps/administra/usuarios/seen", **as(agent)
    expect(response).to have_http_status(:not_found)

    post "#{base}/news/seen", **as(agent)
    expect(response.parsed_body['pending']).to eq(0)
    get base, **as(agent)
    expect(response.parsed_body.dig('news', 'pending')).to eq(0)
  end
end

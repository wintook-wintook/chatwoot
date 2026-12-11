# frozen_string_literal: true

require 'rails_helper'

# Plan-Encuestas — Catálogos › Encuestas, la entrevista, mandar a mano y los resultados.
RSpec.describe 'Encuestas' do
  let(:account) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) do
    create(:user, account: account, role: :agent).tap do |user|
      seller = AccessRole.for_account(account).find { |r| r.key == 'seller' }
      account.account_users.find_by(user: user).update!(access_role: seller)
    end
  end
  let(:contact) { create(:contact, account: account, name: 'Ana', email: 'ana@example.com') }
  let(:base) { "/api/v1/accounts/#{account.id}" }

  it 'el Administrador crea una desde plantilla, la edita y le pone cuándo se manda' do
    post "#{base}/surveys", params: { preset: 'nps' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    id = response.parsed_body.dig('survey', 'id')

    patch "#{base}/surveys/#{id}", params: { survey: { name: 'NPS trimestral', settings: { every_days: 90, low: { hours: 24 } } } },
                                   headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('survey', 'name')).to eq('NPS trimestral')

    put "#{base}/surveys/#{id}/triggers", params: { triggers: [{ event: 'contract_renewal', conditions: { days_before: 30 }, delay_minutes: 0 }] },
                                          headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('survey', 'triggers', 0)).to include('event' => 'contract_renewal', 'conditions' => { 'days_before' => 30 })

    get "#{base}/surveys", headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['surveys'].pluck('name')).to eq(['NPS trimestral'])
    expect(response.parsed_body['can_edit']).to be(false)
  end

  it 'quien no es de catálogos no la cambia' do
    survey = Surveys::Presets.create!(account, 'nps')
    patch "#{base}/surveys/#{survey.id}", params: { survey: { name: 'x' } }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized).or have_http_status(:forbidden)
  end

  it 'entrevista: la llena el equipo con el cliente y sale en su ficha' do
    survey = Surveys::Presets.create!(account, 'interview')
    post "#{base}/survey_responses", params: { survey_id: survey.id, contact_id: contact.id,
                                               answers: { need: 'Controlar su inventario', urgency: 'Este mes', budget: 'sí' } },
                                     headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
    expect(response.parsed_body.dig('response', 'channel')).to eq('interview')

    get "#{base}/survey_responses", params: { contact_id: contact.id }, headers: agent.create_new_auth_token
    row = response.parsed_body['responses'].first
    expect(row['answers']['budget']['value']).to eq('yes')
    expect(row['created_by']).to eq(agent.name)
  end

  it 'mandar a mano: da la liga para copiarla' do
    survey = Surveys::Presets.create!(account, 'service')
    post "#{base}/survey_responses/invite", params: { survey_id: survey.id, contact_id: contact.id, send: false },
                                            headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['url']).to match(%r{/opinion/\w+\z})
    expect(response.parsed_body['status']).to eq('pending')
  end

  it 'resultados: el Administrador ve todo; el agente, lo que lo califica a él' do
    survey = Surveys::Presets.create!(account, 'nps')
    Surveys::Recorder.new(survey, { 'nps' => '10' }, channel: 'link', contact: contact, evaluated_user: agent).call
    Surveys::Recorder.new(survey, { 'nps' => '2' }, channel: 'link', contact: create(:contact, account: account), evaluated_user: admin).call

    get "#{base}/survey_responses/results", headers: admin.create_new_auth_token
    expect(response.parsed_body['summary']).to include('responses' => 2, 'nps' => 0)

    get "#{base}/survey_responses/results", headers: agent.create_new_auth_token
    expect(response.parsed_body).to include('sees_all' => false)
    expect(response.parsed_body['summary']).to include('responses' => 1, 'nps' => 100)
  end
end

# frozen_string_literal: true

require 'rails_helper'

# Plan-Encuestas (2026-12-08) — pestaña «Encuestas» del contacto: todo lo que contestó, con sus preguntas, y
# «Analizar con Dali» (Surveys::ContactDiagnosis), que se guarda en el contacto. OpenAI no se llama: se simula.
RSpec.describe 'Diagnóstico de encuestas del contacto' do
  let(:account) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'Ana', email: 'ana@example.com') }
  let(:survey) { Surveys::Presets.create!(account, 'nps') }
  let(:base) { "/api/v1/accounts/#{account.id}/survey_responses" }
  let(:ai) do
    { 'status' => 'at_risk', 'summary' => 'Bajó su calificación por la entrega tardía.', 'likes' => ['El trato'],
      'dislikes' => ['Entrega tarde'], 'trend' => 'De 9 a 4', 'actions' => ['Llamarle hoy'], 'quotes' => ['Nadie me avisó'] }
  end

  before do
    key = survey.questions.first['key']
    SurveyResponse.create!(account: account, survey: survey, contact: contact, channel: 'whatsapp', nps: 4, answered_at: 1.day.ago,
                           answers: { key => { 'text' => survey.questions.first['text'], 'type' => 'nps', 'value' => 4 } })
    allow_any_instance_of(Surveys::ContactDiagnosis).to receive(:available?).and_return(true) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Surveys::ContactDiagnosis).to receive(:chat).and_return(ai) # rubocop:disable RSpec/AnyInstance
  end

  it 'lo analiza, lo guarda en el contacto y la lista lo trae con las preguntas de cada encuesta', :aggregate_failures do
    post "#{base}/diagnosis", params: { contact_id: contact.id }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['diagnosis']).to include('status' => 'at_risk', 'responses' => 1, 'new_responses' => 0)

    get base, params: { contact_id: contact.id }, headers: admin.create_new_auth_token
    body = response.parsed_body
    expect(body['diagnosis']).to include('summary' => 'Bajó su calificación por la entrega tardía.')
    expect(body['questions'][survey.id.to_s].keys).to include(survey.questions.first['key'])
  end

  it 'si contesta otra después, avisa que hay respuestas nuevas' do
    Surveys::ContactDiagnosis.new(account: account).call(contact)
    SurveyResponse.create!(account: account, survey: survey, contact: contact, channel: 'link', nps: 10, answered_at: Time.current, answers: {})
    get base, params: { contact_id: contact.id }, headers: admin.create_new_auth_token
    expect(response.parsed_body['diagnosis']).to include('new_responses' => 1)
  end

  it 'sin IA lo dice' do
    allow_any_instance_of(Surveys::ContactDiagnosis).to receive(:available?).and_return(false) # rubocop:disable RSpec/AnyInstance
    post "#{base}/diagnosis", params: { contact_id: contact.id }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end
end

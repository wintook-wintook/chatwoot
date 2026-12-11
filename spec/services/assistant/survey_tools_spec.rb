# frozen_string_literal: true

require 'rails_helper'

# Plan-Encuestas — Dali contesta «¿cómo nos califican?» con Surveys::Report.
RSpec.describe Assistant::SurveyTools do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:tools) { Assistant::Tools.new(account: account, user: user, grant: Access::Grant.new(nil, nil), zone: Time.zone) }

  it 'da el NPS, por persona y los comentarios' do
    survey = Surveys::Presets.create!(account, 'nps')
    Surveys::Recorder.new(survey, { 'nps' => '9', 'why' => 'Rápidos' }, channel: 'link', contact: create(:contact, account: account),
                                                                        evaluated_user: user).call
    out = tools.call('survey_summary', { 'period' => 'month' })[:result]
    expect(out[:summary]).to include(responses: 1, nps: 100)
    expect(out[:by_person].first).to include(user_id: user.id)
    expect(out[:comments].first[:comment]).to eq('Rápidos')
  end

  # 2026-12-08: «¿cómo está Ana según sus encuestas?» — el diagnóstico de su pestaña Encuestas.
  it 'da el diagnóstico de un cliente y usa el guardado si no hay respuestas nuevas', :aggregate_failures do
    contact = create(:contact, account: account, name: 'Ana')
    survey = Surveys::Presets.create!(account, 'nps')
    Surveys::Recorder.new(survey, { 'nps' => '3', 'why' => 'Tarde' }, channel: 'link', contact: contact).call
    diagnosis = { 'status' => 'upset', 'summary' => 'Molesta por la entrega.', 'likes' => [], 'dislikes' => ['Tarde'] }
    allow_any_instance_of(Surveys::ContactDiagnosis).to receive(:chat).and_return(diagnosis) # rubocop:disable RSpec/AnyInstance

    out = tools.call('contact_survey_diagnosis', { 'contact_id' => contact.id })[:result]
    expect(out).to include('status' => 'upset', :contact => 'Ana')
    tools.call('contact_survey_diagnosis', { 'contact_id' => contact.id })
    expect(contact.reload.additional_attributes['survey_diagnosis']).to include('status' => 'upset', 'responses' => 1)
  end
end

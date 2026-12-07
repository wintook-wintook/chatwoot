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
end

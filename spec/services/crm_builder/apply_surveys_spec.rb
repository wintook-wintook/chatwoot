# frozen_string_literal: true

require 'rails_helper'

# Plan-Encuestas — la pieza «Encuestas» del Constructor: prende el módulo, crea la encuesta con su «cuándo se manda» y
# deshacer la quita (o la desactiva si ya tiene respuestas).
RSpec.describe CrmBuilder::Apply do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:blueprint) { AccountBlueprint.draft_for(account, admin) }

  it 'arma la encuesta de la plantilla con su disparador y deshacer la regresa' do
    blueprint.update!(data: CrmBuilder::Plan.merge(blueprint.data, 'surveys' => %w[service inventada]))
    labels = CrmBuilder::Diff.new(CrmBuilder::Snapshot.new(account).call, blueprint.reload.data).changes.pluck('label')
    expect(labels).to include('Encuesta «Satisfacción del servicio»')

    described_class.new(blueprint, admin).call
    survey = Survey.find_by(account_id: account.id, preset: 'service')
    expect(survey.survey_triggers.pluck(:event)).to eq(['case_closed'])

    CrmBuilder::Undo.new(AccountBlueprint.last_built(account)).call
    expect(Survey.exists?(survey.id)).to be(false)
  end
end

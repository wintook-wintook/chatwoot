# frozen_string_literal: true

require 'rails_helper'

# Constructor (2026-12-18): encuestas con preguntas propias; crear o actualizar por nombre y deshacer.
RSpec.describe CrmBuilder::SurveyForms do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:questions) do
    [{ 'text' => 'Nombre', 'type' => 'open' },
     { 'text' => '¿La demostración te ayudó a entender cómo funciona?', 'type' => 'yesno' },
     { 'text' => '¿Cuáles son tus dudas?', 'type' => 'open', 'show_if' => { 'question' => 2, 'answer' => 'No' } },
     { 'text' => '¿Mensual o anual?', 'type' => 'choice', 'options' => %w[Mensual Anual] }] +
      (5..19).map { |n| { 'text' => "Pregunta #{n}", 'type' => 'open' } }
  end
  let(:plan) { { described_class::KEY => described_class.normalize([{ 'name' => 'Entrevista de diagnóstico', 'questions' => questions }]) } }

  def changes = described_class.changes({ described_class::KEY => described_class.snapshot(account) }, plan) { nil }

  it 'limpia las 19 preguntas con sus tipos y la condición por número de pregunta' do
    form = plan[described_class::KEY].first
    expect(form['questions'].size).to eq(19)
    expect(form['questions'][2]['show_if']).to eq('key' => 'q2', 'equals' => 'no')
    expect(form['questions'][3]['options']).to eq(%w[Mensual Anual])
    again = described_class.normalize(plan[described_class::KEY]).first
    expect(again['questions'][2]['show_if']).to eq('key' => 'q2', 'equals' => 'no')
  end

  it 'sin esa encuesta, la crea; deshacer la borra' do
    list = changes
    expect(list.first).to include('action' => 'add', 'label' => 'Encuesta «Entrevista de diagnóstico» con 19 preguntas')

    result = { 'done' => [], 'skipped' => [] }
    record = described_class.apply!(account, user, list, result)
    survey = Survey.find(record['created'].first)
    expect(survey.questions.size).to eq(19)

    report = { 'undone' => [], 'kept' => [] }
    described_class.undo!(account, record, report)
    expect(Survey.exists?(survey.id)).to be(false)
  end

  it 'si ya existe con otras preguntas, la actualiza; deshacer le regresa las de antes' do
    old = Surveys::Presets.create!(account, 'interview', user: user)
    old.update!(name: 'Entrevista de diagnóstico')
    before = old.reload.questions

    list = changes
    expect(list.first).to include('action' => 'update')
    expect(list.first['label']).to include("19 preguntas (antes #{before.size})")

    record = described_class.apply!(account, user, list, { 'done' => [], 'skipped' => [] })
    expect(old.reload.questions.size).to eq(19)

    described_class.undo!(account, record, { 'undone' => [], 'kept' => [] })
    expect(old.reload.questions).to eq(before)
  end

  it 'si ya está igual, no hay nada que construir' do
    Survey.create!(account: account, name: 'Entrevista de diagnóstico', questions: plan[described_class::KEY].first['questions'])

    expect(changes).to be_empty
  end
end

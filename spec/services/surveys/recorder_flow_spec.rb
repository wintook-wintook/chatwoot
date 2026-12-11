# frozen_string_literal: true

require 'rails_helper'

# Plan-Encuestas — el corazón: preguntas, respuesta con sus medidas, reglas contra el cansancio, disparadores, cerrar el
# ciclo (caso de recuperación y promotor), lo de antes copiado al registro y los resultados.
RSpec.describe Surveys::Recorder do
  let(:account) { create(:account, locale: 'es') }
  let(:tech) { create(:user, account: account, role: :agent, name: 'Técnico Uno') }
  let(:contact) { create(:contact, account: account, name: 'Ana Cliente') }
  let(:survey) { Surveys::Presets.create!(account, 'service') }
  let(:support) { CaseType.create!(account: account, name: 'Soporte', color: '#2781F6', case_class: :support) }

  def ticket!(**attrs)
    CaseTicket.create!({ account: account, case_type: support, contact: contact, title: 'No imprime', priority: :medium }.merge(attrs))
  end

  def answer(values, **attrs) = described_class.new(survey, values, channel: 'link', contact: contact, **attrs).call

  it 'limpia las preguntas: tipos, baja de fábrica y «solo si salió baja» que apunta atrás' do
    rows = Surveys::Questions.normalize([{ 'type' => 'nps', 'text' => '¿Nos recomiendas?' },
                                         { 'type' => 'open', 'text' => '¿Qué falló?', 'show_if' => { 'key' => 'q1', 'below' => 7 } },
                                         { 'type' => 'inventado', 'text' => 'x' }])
    expect(rows.pluck('type')).to eq(%w[nps open])
    expect(rows.first['low']).to eq(6)
    expect(rows.last['show_if']).to eq('key' => 'q1', 'below' => 7)
  end

  it 'guarda la respuesta con sus medidas; «¿qué falló?» solo cuenta si salió baja' do
    good = answer({ 'rating' => '5', 'ces' => '7', 'why' => 'no debería guardarse' })
    expect(good).to have_attributes(csat: 5, ces: 7, band: 'good', low: false, comment: nil)

    bad = answer({ 'rating' => '2', 'ces' => '3', 'why' => 'Tardaron mucho' })
    expect(bad).to have_attributes(band: 'bad', low: true, comment: 'Tardaron mucho')
  end

  it 'falta lo obligatorio: no guarda' do
    expect { answer({ 'ces' => '5' }) }.to raise_error(described_class::Invalid, /Falta contestar/)
  end

  it 'la invitación contestada ya no acepta otra respuesta' do
    invitation = Surveys::Inviter.new(survey, contact, manual: true, deliver: false).call
    answer({ 'rating' => '4', 'ces' => '6' }, invitation: invitation)
    expect(invitation.reload).to be_answered
    expect { answer({ 'rating' => '4', 'ces' => '6' }, invitation: invitation) }.to raise_error(described_class::Invalid)
  end

  describe 'reglas contra el cansancio' do
    it 'máximo por periodo, una por origen y no con un caso abierto' do
      ticket = ticket!
      throttle = Surveys::Throttle.new(account)
      expect(throttle.reason(survey, contact, ticket)).to be_nil # el caso abierto es el mismo de donde sale

      other = ticket!
      expect(throttle.reason(survey, contact)).to eq('open_case')
      other.update_columns(status: CaseTicket.statuses['closed']) # rubocop:disable Rails/SkipsModelValidations
      ticket.update_columns(status: CaseTicket.statuses['closed']) # rubocop:disable Rails/SkipsModelValidations

      SurveyInvitation.create!(account: account, survey: survey, contact: contact, source: ticket, status: :sent, sent_at: Time.current)
      expect(throttle.reason(survey, contact, ticket)).to eq('same_source')
      SurveyInvitation.create!(account: account, survey: survey, contact: contact, status: :sent, sent_at: Time.current)
      expect(throttle.reason(survey, contact)).to eq('too_many')
    end
  end

  describe 'disparadores' do
    it 'al cerrar el caso manda la encuesta (y la calificación de siempre ya no sale)' do
      survey.survey_triggers.create!(account: account, event: 'case_closed')
      ticket = ticket!(assignee: tech)
      allow(CustomerNotice).to receive(:new).and_return(instance_double(CustomerNotice, deliver: :pending, used_conversation: nil))

      expect(Surveys::Triggers.covers?(ticket)).to be(true)
      ticket.update!(status: :resolved)

      invitation = SurveyInvitation.find_by(source: ticket)
      expect(invitation).to have_attributes(evaluated_user_id: tech.id, case_ticket_id: ticket.id)
      expect(invitation.status).to eq('pending') # sin WhatsApp ni correo: se manda a mano con su liga
    end
  end

  describe 'cerrar el ciclo' do
    let(:recovery_type) { support }

    it 'calificación baja: abre el caso de recuperación para quien lo atendió' do
      survey.update!(settings: survey.settings.merge('low' => { 'case_type_id' => recovery_type.id, 'assignee' => 'evaluated', 'hours' => 24 }))
      response = answer({ 'rating' => '1', 'ces' => '2', 'why' => 'Nadie me contestó' }, evaluated_user: tech)
      Surveys::FollowUp.new(response).call

      recovery = response.reload.recovery_case
      expect(recovery).to be_present
      expect(recovery.title).to include('Ana Cliente')
      expect(recovery.assignee).to eq(tech)
      expect(recovery.description).to include('Nadie me contestó')
    end

    it 'promotor: le pide reseña y referido' do
      survey.update!(settings: survey.settings.merge('promoter' => { 'review_url' => 'https://g.page/r/abc', 'referral' => true }))
      delivery = instance_double(Surveys::Delivery)
      allow(Surveys::Delivery).to receive(:new).and_return(delivery)
      allow(delivery).to receive(:deliver).and_return(:sent)

      Surveys::FollowUp.new(answer({ 'rating' => '5', 'ces' => '7' })).call
      expect(delivery).to have_received(:deliver).with(include('https://g.page/r/abc').and(include('/opinion/r/')), subject: anything)
    end
  end

  describe 'lo de antes también cae aquí' do
    it 'la calificación al cerrar un caso (portal del servicio)' do
      ticket = ticket!(assignee: tech)
      ticket.update_columns(status: CaseTicket.statuses['resolved']) # rubocop:disable Rails/SkipsModelValidations
      ticket.reload.rate_service!(2, 'Llegó tarde')

      mirrored = SurveyResponse.find_by(legacy_key: "case:#{ticket.id}")
      expect(mirrored).to have_attributes(csat: 2, band: 'bad', low: true, comment: 'Llegó tarde', evaluated_user_id: tech.id)
      expect(mirrored.title).to eq('Calificación al cerrar el caso')
    end
  end

  describe 'resultados' do
    it 'NPS, satisfacción, por persona y la recuperación' do
      nps = Surveys::Presets.create!(account, 'nps')
      [10, 9, 8, 3].each do |score|
        described_class.new(nps, { 'nps' => score.to_s }, channel: 'link', contact: create(:contact, account: account), evaluated_user: tech).call
      end
      report = Surveys::Report.new(account).call
      expect(report[:summary]).to include(responses: 4, nps: 25, promoters: 2, passives: 1, detractors: 1, low: 1)
      expect(report[:by_person].first).to include(user_id: tech.id, responses: 4)
    end
  end

  it 'el agente de IA sabe cómo calificó el cliente (solo con el módulo)' do
    answer({ 'rating' => '1', 'ces' => '1', 'why' => 'Muy mal' })
    note = Surveys::AgentNote.block(contact)
    expect(note).to include('OPINIÓN DEL CLIENTE').and(include('1.0 de 5')).and(include('trátalo con cuidado'))
  end
end

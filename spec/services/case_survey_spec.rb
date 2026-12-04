# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F1.5 Calificar al cerrar: al resolver un caso de servicio se le pide al cliente que
# califique (una vez, con la liga de su portal), el tipo lo puede apagar, y el CSAT de Chatwoot no sale encima.
RSpec.describe CaseSurvey do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Ana Soporte') }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte') }
  let(:inbox) { create(:inbox, account: account) }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:support) { CaseType.create!(account: account, name: 'Soporte', color: '#2781F6', case_class: :support) }
  let(:ticket) do
    CaseTicket.create!(account: account, case_type: support, contact: contact, assignee: agent, conversation: conversation,
                       title: 'No imprime', description: 'La impresora no imprime', priority: :medium)
  end

  def resolve!(case_ticket)
    perform_enqueued_jobs { case_ticket.update!(status: :resolved) }
    case_ticket.reload
  end

  it 'al resolver pide la calificación por la conversación del caso, una sola vez' do
    resolve!(ticket)
    expect(ticket.survey_requested_at).to be_present
    message = conversation.messages.outgoing.last
    expect(message.content).to include(ticket.folio, "/servicio/#{ticket.report_token}")
    expect(described_class.recent_for?(conversation)).to be(true)

    expect { described_class.new(ticket).call }.not_to(change { conversation.messages.count })
  end

  it 'no la pide si el tipo la apagó, si ya calificó o sin la capacidad' do
    support.update!(field_settings: { 'ask_rating' => false })
    expect(resolve!(ticket).survey_requested_at).to be_nil

    support.update!(field_settings: {})
    ticket.update_columns(status: CaseTicket.statuses['resolved'], csat_rating: 5) # rubocop:disable Rails/SkipsModelValidations
    expect(described_class.new(ticket.reload).call).to eq(:skipped)

    capability_off(:case_survey)
    other = CaseTicket.create!(account: account, case_type: support, contact: contact, title: 'Otro', description: 'x',
                               priority: :medium, status: :resolved)
    expect(described_class.new(other).eligible?).to be(false)
  end

  it 'las oportunidades no la piden' do
    sales = CaseType.create!(account: account, name: 'Venta', color: '#8b5cf6', case_class: :commercial)
    opp = CaseTicket.create!(account: account, case_type: sales, contact: contact, title: 'Venta', description: 'x',
                             priority: :medium, status: :resolved)
    expect(described_class.new(opp).eligible?).to be(false)
  end

  it 'el CSAT de Chatwoot no sale si ya se pidió la del caso' do
    inbox.update!(csat_survey_enabled: true)
    resolve!(ticket)
    conversation.update!(status: :resolved)
    service = MessageTemplates::HookExecutionService.new(message: conversation.messages.last)
    expect(service.send(:should_send_csat_survey?)).to be_falsey
  end

  it 'el portal de un caso de soporte sirve para calificar' do
    resolve!(ticket)
    get_path = "/servicio/#{ticket.report_token}"
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.get get_path
    expect(session.response).to have_http_status(:ok)
    expect(session.response.body).to include('csat')
  end
end

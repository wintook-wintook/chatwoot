# frozen_string_literal: true

require 'rails_helper'

# «Atención a clientes» (2026-12-10): mensajes finales que manda el sistema, no la IA, al levantar el caso (con su
# folio) y al pasarlo al equipo. Vacío = el agente se despide como antes (customers_spec.rb).
RSpec.describe 'Atención a clientes › mensajes finales' do # rubocop:disable RSpec/DescribeClass
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'John') }
  let(:support_user) { create(:user, account: account, role: :agent, name: 'Sara Soporte') }
  let(:billing_user) { create(:user, account: account, role: :agent, name: 'Ana Cobranza') }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: nil) }
  let(:areas) do
    { 'support' => { 'on' => true, 'user_id' => support_user.id, 'details' => false },
      'admin' => { 'on' => true, 'user_id' => billing_user.id } }
  end

  def save_agent(extra)
    Motor2::Functions::Form.new(account, { kind: 'customers', name: 'Clientes', enabled: true, inbox_ids: [inbox.id],
                                           settings: { 'welcome' => '', 'business_what' => 'Software', 'areas' => areas,
                                                       'identify' => 'no' }.merge(extra) }, user: admin).save
  end

  def tool_call(name, args)
    { 'role' => 'assistant', 'content' => nil,
      'tool_calls' => [{ 'id' => "call_#{name}", 'type' => 'function', 'function' => { 'name' => name, 'arguments' => args.to_json } }] }
  end

  def answer(text) = { 'role' => 'assistant', 'content' => text }

  def stub_model(*replies)
    allow_any_instance_of(Motor2::Runner).to receive(:complete).and_return(*replies) # rubocop:disable RSpec/AnyInstance
  end

  def triage(area, **extra)
    result = { 'atender' => { 'area' => area, 'intencion' => 'algo', 'suficiente' => true }.merge(extra.stringify_keys),
               'pendientes' => [] }
    allow_any_instance_of(Motor2::Triage).to receive(:call).and_return(result) # rubocop:disable RSpec/AnyInstance
  end

  def incoming(text)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: text, sender: contact)
  end

  def reply_to(message) = Motor2::ReplyJob.perform_now(message.id)

  def last_sent = conversation.messages.outgoing.where(private: false).order(:id).last&.content

  before do
    admin
    create(:integrations_hook, account: account, app_id: 'openai', status: 'enabled', settings: { 'api_key' => 'sk-test' })
    allow_any_instance_of(Motor2::AnswerCheck).to receive_messages(answers?: true, about_business?: true) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Motor2::AnswerExtractor).to receive(:call).and_return({}) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Motor2::EvidenceCheck).to receive(:call).and_return({ 'tipo' => 'exacta' }) # rubocop:disable RSpec/AnyInstance
    account.case_types.create!(name: 'Soporte', case_class: :support)
  end

  it 'al levantar el caso: el sistema manda el mensaje con el folio' do
    save_agent('case_message' => 'Listo, {{contacto}}. Tu folio es {{folio}}. Te avisamos por aquí.', 'handoff_message' => '')
    triage('support', severidad: 1)
    stub_model(tool_call('crear_caso', { titulo: 'No abre el sistema', descripcion: 'Desde hoy' }), answer(Motor2::Runner::NO_MESSAGE))
    reply_to(incoming('No me abre el sistema, no puedo trabajar'))

    folio = ContactTracking.find_by(conversation_id: conversation.id).motor2_state['case_folio']
    expect(folio).to be_present
    expect(last_sent).to eq("Listo, Mario. Tu folio es #{folio}. Te avisamos por aquí.")
  end

  it 'al pasarlo al equipo: el mensaje con la persona del área' do
    save_agent('handoff_message' => 'Claro, {{contacto}}. {{asesor}} te escribe {{cuando}}.')
    triage('admin', intencion: 'corregir RFC')
    stub_model(tool_call('canalizar', { motivo: 'Corregir el RFC' }), answer(Motor2::Runner::NO_MESSAGE))
    reply_to(incoming('Mi factura tiene mal el RFC'))

    expect(conversation.reload.assignee_id).to eq(billing_user.id)
    expect(last_sent).to eq('Claro, Mario. Ana Cobranza te escribe en un momento.')
  end

  it 'vacío: el agente se despide como antes' do
    save_agent('handoff_message' => '', 'case_message' => '')
    triage('admin', intencion: 'corregir RFC')
    stub_model(tool_call('canalizar', { motivo: 'Corregir el RFC' }), answer('Le paso tu solicitud al equipo administrativo.'))
    reply_to(incoming('Mi factura tiene mal el RFC'))
    expect(last_sent).to eq('Le paso tu solicitud al equipo administrativo.')
  end

  it 'un agente nuevo trae los dos mensajes por omisión' do
    agent = Motor2::Functions::Form.new(account, { kind: 'customers', name: 'Nuevo', inbox_ids: [inbox.id], settings: {} }, user: admin).save
    expect(agent.motor2['answers']).to include('case_message' => Motor2::Welcome.default_closing(account, 'case'),
                                               'handoff_message' => Motor2::Welcome.default_closing(account, 'handoff'))
  end
end

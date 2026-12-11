# frozen_string_literal: true

require 'rails_helper'

# Encuestas en el agente (2026-12-09): cada encuesta que se le manda al cliente se integra al agente listo que lo
# atiende (Motor2::Skills::SurveyInvites); sin agente, la persona ve una nota (Surveys::ReplyNote).
RSpec.describe Motor2::Skills::SurveyInvites do
  let(:account) { create(:account, locale: 'es') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Ana Cliente') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:survey) { Surveys::Presets.create!(account, 'service') }
  let(:agent) do
    Motor2::Functions::Form.new(account, { kind: 'customers', name: 'Clientes', enabled: true, inbox_ids: [inbox.id], settings: {} },
                                user: admin).save
  end

  # El turno se arma cada vez (como en cada mensaje): ve las encuestas que hay en ese momento.
  def skill
    turn = Motor2::Runner.new(Motor2::Config.new(agent.reload), state: Motor2::State.new, conversation: conversation)
    turn.instance_variable_set(:@skills, Motor2::Skills.for(turn))
    turn.send(:find_skill, 'survey_invites')
  end

  def invite!(sent_at: 2.hours.ago)
    invitation = Surveys::Inviter.new(survey, contact, manual: true, deliver: false).call
    invitation.update!(status: :sent, sent_at: sent_at)
    invitation
  end

  it 'sin encuesta mandada no hay nada; con una, el agente la sabe: cuál, cuándo, su liga y sus preguntas' do
    expect(skill).to be_nil

    invitation = invite!
    known = skill
    known.prepare([])
    expect(known.memory).to include('ENCUESTAS QUE LE MANDAMOS', "«#{survey.name}»", 'hace', invitation.url, '1) ')
    expect(known.instructions).to include('no le insistas')
  end

  it 'lo que contesta en el chat se guarda en esa encuesta (canal agent) y deja de estar pendiente' do
    invitation = invite!
    rating, ces = survey.questions.values_at(0, 1)
    result = skill.call('contestar_encuesta', { 'encuesta' => 1,
                                                'respuestas' => [{ 'pregunta' => 1, 'valor' => '5' }, { 'pregunta' => 2, 'valor' => '7' }] })
    expect(result[:ok]).to be(true)
    response = SurveyResponse.where(survey_id: survey.id).last
    expect(response).to have_attributes(channel: 'agent', contact_id: contact.id, survey_id: survey.id)
    expect(response.answers.keys).to include(rating['key'], ces['key'])
    expect(invitation.reload).to be_answered
  end

  it 'si falta lo obligatorio no guarda y le dice qué preguntar' do
    invite!
    result = skill.call('contestar_encuesta', { 'encuesta' => 1, 'respuestas' => [{ 'pregunta' => 2, 'valor' => '5' }] })
    expect(result[:error]).to include('Pregúntale lo que falta')
    expect(SurveyResponse.where(survey_id: survey.id)).to be_empty
  end

  it 'la que ya se le recordó: el agente sabe que no debe volver a mencionarla' do
    invitation = invite!
    known = skill
    known.prepare([{ role: 'assistant', content: "Aquí está tu encuesta: #{invitation.url}" }])
    expect(known.memory).to include('YA se la recordaste')
  end

  describe 'sin agente en la conversación' do
    def write
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming,
                       content: '¿qué es esto?', sender: contact)
    end

    it 'la persona ve una nota, una sola vez por encuesta' do
      invite!
      2.times { Surveys::ReplyNote.call(write) }
      notes = conversation.messages.where(private: true).pluck(:content)
      expect(notes.size).to eq(1)
      expect(notes.first).to include("«#{survey.name}»")
    end

    it 'con un agente atendiéndola, no hay nota (lo atiende el agente)' do
      invite!
      create(:contact_tracking, account: account, contact: contact, inbox: inbox, conversation: conversation,
                                tracking_template: agent, status: 'active')
      Surveys::ReplyNote.call(write)
      expect(conversation.messages.where(private: true)).to be_empty
    end
  end
end

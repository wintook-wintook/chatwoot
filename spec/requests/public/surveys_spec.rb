# frozen_string_literal: true

require 'rails_helper'

# Plan-Encuestas — donde el cliente contesta: su liga, la liga general / QR y el referido de un promotor.
RSpec.describe 'Encuesta pública' do
  let(:account) { create(:account, locale: 'es') }
  let!(:contact) { create(:contact, account: account, name: 'Ana', phone_number: '+525511112222') }
  let(:survey) { Surveys::Presets.create!(account, 'service') }

  it 'su liga: ve las preguntas, contesta y queda la respuesta; una sola vez' do
    invitation = Surveys::Inviter.new(survey, contact, manual: true, deliver: false).call
    get invitation.path
    expect(response.body).to include('¿Cómo calificas el servicio que te dimos?')

    post invitation.path, params: { answers: { rating: '4', ces: '6' } }
    expect(response.body).to include('¡Gracias por tu opinión!')
    expect(SurveyResponse.last).to have_attributes(contact_id: contact.id, csat: 4, survey_invitation_id: invitation.id)

    get invitation.path
    expect(response.body).to include('ya se contestó')
  end

  it 'la liga general (QR): encuentra al cliente por su teléfono o lo da de alta' do
    post survey.public_path, params: { name: 'Ana', reach: '55 1111 2222', answers: { rating: '5', ces: '7' } }
    expect(SurveyResponse.last).to have_attributes(contact_id: contact.id, channel: 'qr')

    post survey.public_path, params: { name: 'Luis Nuevo', reach: 'luis@example.com', answers: { rating: '3', ces: '4' } }
    expect(SurveyResponse.last.contact).to have_attributes(name: 'Luis Nuevo', email: 'luis@example.com')
  end

  it 'el referido de un promotor entra como prospecto con el responsable de quien recomendó' do
    owner = create(:user, account: account)
    contact.update!(owner_id: owner.id)
    response_row = Surveys::Recorder.new(survey, { 'rating' => '5', 'ces' => '7' }, channel: 'link', contact: contact).call
    path = "/opinion/r/#{Surveys::Referral.token(response_row)}"

    get path
    expect(response.body).to include('Recomienda a alguien')
    post path, params: { name: 'Pedro Referido', reach: '5533334444', note: 'Necesita cotización' }
    lead = account.contacts.find_by(phone_number: '+525533334444')
    expect(lead).to have_attributes(name: 'Pedro Referido', contact_type: 'lead', owner_id: owner.id)
    expect(lead.additional_attributes['referral_note']).to include('Ana', 'Necesita cotización')
  end
end

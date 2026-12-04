require 'rails_helper'

RSpec.describe ContactTrackings::ServiceRequests::Status do
  it 'solo responde con el resumen cuando preguntan por SUS servicios (conv. 398)' do
    suyos = ['no entendí son dos grúas?', '¿cuántos servicios tengo?', '¿cómo quedaron mis grúas?', '¿qué me apartaste?']
    otros = ['¿Qué tipos de grúas manejan?', 'necesito dos grúas para el lunes', '¿tienen hiab?']

    expect(suyos.map { |t| described_class.asked?(t) }).to all(be(true))
    expect(otros.map { |t| described_class.asked?(t) }).to all(be(false))
  end

  it 'booked_text (03/12/2026, conv. 72): los servicios con horario, a la hora de su tarea (no la que pidió)' do
    account = create(:account)
    conversation = create(:conversation, account: account)
    tipo = CaseType.create!(account: account, name: 'Renta', color: '#3b82f6')
    CaseTicket.create!(account: account, conversation: conversation, contact: conversation.contact, case_type: tipo, title: 'x',
                       metadata: { 'servicio' => { 'label' => 'Flete contenedor frío', 'date' => '2026-11-28', 'time' => '20:00' },
                                   'estado' => 'apartado', 'meeting_id' => 7 })
    inicio = Time.find_zone('America/Mexico_City').local(2026, 11, 28, 22)
    allow(CaseMeeting).to receive(:find_by).with(id: 7).and_return(instance_double(CaseMeeting, starts_at: inicio))

    texto = described_class.booked_text(conversation, 'America/Mexico_City')
    expect(texto).to include('Flete contenedor frío').and include('sáb 28 nov 22:00').and include('apartado')
    expect(described_class.booked_text(create(:conversation, account: account), 'America/Mexico_City')).to be_nil
  end
end

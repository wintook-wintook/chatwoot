# frozen_string_literal: true

require 'rails_helper'

# Motor 2.0 — en un correo, lo que escribió el cliente sin la cita de nuestro correo. «Quiero más información» con la
# cita «…responde REGISTRADO…» no es que ya se registró.
RSpec.describe Motor2::QuoteStrip do
  let(:quoted_gmail) do
    "Quiero más información\n\nEl lun, 7 dic 2026 a las 10:00, Andrés de Marketing <andres@empresa.mx>\nescribió:\n\n" \
      "> Hola Mario, te invito al webinar.\n> Cuando te registres, responde REGISTRADO.\n"
  end

  it 'quita la cita de Gmail (encabezado partido en dos renglones y «>»)' do
    expect(described_class.call(quoted_gmail)).to eq('Quiero más información')
  end

  it 'quita «On … wrote:», «-----Original Message-----» y el bloque De/Enviado de Outlook' do
    expect(described_class.call("Va\nOn Mon, Dec 7, 2026 at 10:00 AM Ana <a@b.mx> wrote:\n> REGISTRADO")).to eq('Va')
    expect(described_class.call("Sí\n-----Original Message-----\nREGISTRADO")).to eq('Sí')
    expect(described_class.call("Gracias\n\nDe: Andrés <a@b.mx>\nEnviado: lunes\nPara: Mario\nResponde REGISTRADO")).to eq('Gracias')
  end

  it 'sin cita queda igual' do
    expect(described_class.call("REGISTRADO\nya quedó")).to eq("REGISTRADO\nya quedó")
    expect(described_class.call('De: lunes a viernes me sirve')).to eq('De: lunes a viernes me sirve')
  end

  describe 'la palabra clave (Motor2::Skills::CampaignNotes#keyword_said?)' do
    let(:notes) do
      Class.new do
        include Motor2::Skills::CampaignNotes

        attr_reader :function

        def initialize(text)
          @function = Struct.new(:goal, :keyword).new('external', 'REGISTRADO')
          @turn = Struct.new(:last_customer).new(text)
        end
      end
    end

    it '«quiero más información» con la cita que dice REGISTRADO NO cuenta como que ya lo hizo' do
      expect(notes.new(quoted_gmail).send(:keyword_said?)).to be(false)
    end

    it 'REGISTRADO escrito por él sí cuenta' do
      expect(notes.new("REGISTRADO\n\nEl lun, 7 dic 2026, Andrés <a@b.mx> escribió:\n> hola").send(:keyword_said?)).to be(true)
    end
  end

  it 'Motor2::MessageText deja al agente solo lo que escribió en un correo' do
    account = create(:account)
    inbox = create(:channel_email, account: account).inbox
    conversation = create(:conversation, account: account, inbox: inbox)
    message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: quoted_gmail)

    expect(Motor2::MessageText.call(message)).to eq('Quiero más información')
  end
end

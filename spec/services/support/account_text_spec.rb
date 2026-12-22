require 'rails_helper'

# docs/preguntas_de_mi_cuenta_plan.md F0: qué va a la cuenta de quien pregunta y qué a los artículos.
RSpec.describe Support::AccountText do
  {
    'Cuales son mis cales de whatsapp' => :account,
    'Cuales canales son de whatsapp en esta cueenta?' => :account,
    '¿Cuántas campañas tengo activas?' => :account,
    'mis agentes' => :account,
    '¿Qué plantillas tenemos aprobadas?' => :account,
    'nuestras bandejas de correo' => :account,
    'qué plan tiene mi cuenta' => :account,
    'puedes dar un diagnostico del canal de whatsapp?' => :account,
    'revisa las campañas de esta semana' => :account,
    'puedes dar un diagnostico de porque no me llegan los mensajes y no salen del canal de whatsapp?' => :problem,
    'Mis mensajes de whatsapp no sale ni llegan' => :problem,
    'Mi WhatsApp no envía' => :problem,
    'revisa esta conversacion /app/accounts/2/conversations/407' => :link
  }.each do |text, kind|
    it "«#{text}» → #{kind}" do
      expect(described_class.kind(text)).to eq(kind)
      expect(described_class.match?(text)).to be(true)
    end
  end

  [
    '¿Cómo conecto mi WhatsApp?',
    '¿Qué es una campaña?',
    'mi duda es sobre facturas',
    '¿Dónde cambio mi contraseña?',
    '¿Cómo reviso las campañas?',
    '¿Se puede copiar el vendedor?',
    'Gracias, me sirvió mucho'
  ].each do |text|
    it "«#{text}» → a los artículos" do
      expect(described_class.match?(text)).to be(false)
    end
  end
end

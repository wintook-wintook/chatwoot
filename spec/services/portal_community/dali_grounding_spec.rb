require 'rails_helper'

# docs/dali_terceros_y_correo_plan.md §9: «Meta me tiene limitado» no es una duda general. La plática completa, en dali_answer_spec.
RSpec.describe PortalCommunity::DaliGrounding do
  let(:held) do
    ['meta me tiene limitado el envío de whatsapp y no sé por qué', 'me sale que hay límite', 'nos bloquearon el número',
     'Meta nos ha restringido la cuenta', 'estamos bloqueados']
  end
  let(:doubts) do
    ['¿cómo funcionan los límites de Meta?', '¿me puedes decir cómo bloquear un contacto?', '¿cuál es el límite de envío?',
     'no me llegan correos']
  end

  it 'reconoce que se lo limitaron a él, no una duda' do
    expect((held + doubts).grep(described_class::HELD)).to eq(held)
  end
end

require 'rails_helper'

RSpec.describe ContactTrackings::ReplyMarks do
  let(:rutas) { "@ruta(saludo #consulta_producto: hola): {{hoja:Servicio Gruas}}\n@ruta(otra #solicita_servicio: x): - -> @crear_ticket\n" }
  let(:texto) { "No tengo la TP-05 en mi lista.\n\n#solicita_servicio\n\n_Servicio Gruas_" }

  def tracking(opciones = '')
    instance_double(ContactTracking, complementary_prompt: "#{rutas}\n[ROL]\nGrúas.\n#{opciones}")
  end

  it 'sin [OPCIONES], el texto sale igual que siempre' do
    expect(described_class.clean(tracking, texto)).to eq(texto)
  end

  it 'sin_etiqueta y sin_hoja quitan la #etiqueta de la rama y el renglón de la hoja' do
    opciones = "[OPCIONES]\n- sin_etiqueta: el cliente no ve la etiqueta\n- sin_hoja\n"

    expect(described_class.clean(tracking(opciones), texto)).to eq('No tengo la TP-05 en mi lista.')
  end

  it 'solo las etiquetas de sus rutas: un «#123» del texto se queda' do
    expect(described_class.clean(tracking("[OPCIONES]\nsin_etiqueta"), 'Tu folio #123 #consulta_producto')).to eq('Tu folio #123')
  end

  it 'AgentOptions ignora lo que no conoce' do
    expect(ContactTrackings::AgentOptions.for(tracking("[OPCIONES]\n- conteos\n- inventada\n\n[OTRA]\nsin_hoja"))).to eq(['conteos'])
  end
end

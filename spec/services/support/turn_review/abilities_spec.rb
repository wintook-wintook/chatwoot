require 'rails_helper'

# G1 (docs/soporte_configuracion_o_codigo_plan.md §3): la lista de lo que sabe cada motor no se puede quedar vieja.
RSpec.describe Support::TurnReview::Abilities do
  let(:abilities) { described_class::ALL }

  def topics(text) = abilities.select { |_key, data| text.match?(data['words']) }.keys

  it 'cada habilidad y clase que nombra existe, y cada directiva se reconoce en el Entrenamiento' do
    ones = abilities.values.pluck('one')
    twos = abilities.values.pluck('two')
    expect(twos.filter_map { |how| how['skill'] } - Motor2::Skills::CATALOG.keys).to eq([])
    expect(twos.filter_map { |how| how['built_in'] }.map(&:safe_constantize)).not_to include(nil)
    expect(abilities.select { |_key, data| data['one']['directive'] }.keys - ['files'])
      .to match_array(Support::TurnReview::AbilitiesOne::TOLD_BY.keys)
    expect((ones + twos).map { |how| how.keys.size }).to all(eq(1))
  end

  it 'una habilidad nueva del 2.0 obliga a decidir aquí si se revisa' do
    reviewed = abilities.values.filter_map { |data| data['two']['skill'] }
    expect(reviewed + described_class::CONFIG['not_reviewed']).to match_array(Motor2::Skills::CATALOG.keys)
  end

  # Los límites se comprueban contra el código: si un motor los aprende, esto falla.
  it 'los límites siguen siendo ciertos' do
    one = Rails.root.glob('app/{jobs/contact_tracking_response_analyzer_job,services/knowledge_base_response_service}.rb').map(&:read).join
    two = Rails.root.glob('app/services/{motor2,ai_follow_ups}/**/*.rb').map(&:read).join
    expect(one).to include("when 'audio'  then parts << '[mensaje de voz]'")
    expect(one).not_to match(/Transcriber|PolicyBalance|Workshop|Quotes?::/)
    expect(two).not_to match(/ExternalDb|ConsultaDirective/)
  end

  it 'reconoce de qué se queja, y una mención no basta para un límite' do
    expect(topics('mi agente no agenda citas')).to eq(['appointments'])
    expect(topics('no manda el catálogo')).to eq(['files'])
    expect(topics('no me levanta el ticket')).to eq(['tickets'])
    expect(topics('no manda la cotización')).to eq(['quote'])
    expect(topics('preguntaron por una cotización y contestó otra cosa')).to eq([])
    expect(topics('dio mal el precio')).to eq([])
  end
end

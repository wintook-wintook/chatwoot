# frozen_string_literal: true

require 'rails_helper'

# «Armarlo con Dali»: solo cambia los combos de los que habló; lo demás se queda como estaba.
RSpec.describe AgentBase::FormatSuggest do
  let(:account) { create(:account) }

  it 'acomoda lo que pidió, deja lo demás y regresa las sugerencias' do
    reply = { 'emojis' => 'none', 'signature' => 'igual', 'spacing' => 'airy', 'bold' => 'igual', 'notes' => 'Con su nombre',
              'tips' => ['Bienvenida de «Ana»: empieza con ¿ de más'] }
    allow_any_instance_of(described_class).to receive(:chat).and_return(reply) # rubocop:disable RSpec/AnyInstance

    result = described_class.new(account, 'sin caritas, separado', current: { 'signature' => 'never' }).call
    expect(result[:format]).to eq('emojis' => 'none', 'signature' => 'never', 'spacing' => 'airy', 'bold' => 'key', 'notes' => 'Con su nombre')
    expect(result[:tips]).to eq(['Bienvenida de «Ana»: empieza con ¿ de más'])
  end

  it 'sin IA: nil' do
    allow_any_instance_of(described_class).to receive(:chat).and_return(nil) # rubocop:disable RSpec/AnyInstance
    expect(described_class.new(account, 'x').call).to be_nil
  end
end

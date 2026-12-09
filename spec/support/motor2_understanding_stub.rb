# frozen_string_literal: true

# Plática guiada (2026-12-09): «Entender el mensaje» (Motor2::Understanding) es una consulta aparte a la IA. En las
# pruebas no hay red: por omisión no entiende nada (nil) y el agente sigue con lo demás. La prueba que la necesita la
# simula con `understood(quiere: 'foto', …)`.
module Motor2UnderstandingHelpers
  def understood(**data)
    result = { 'quiere' => 'otro', 'busca' => '', 'sobre' => nil, 'no_tiene' => [] }.merge(data.stringify_keys)
    allow_any_instance_of(Motor2::Understanding).to receive(:call).and_return(result) # rubocop:disable RSpec/AnyInstance
  end
end

RSpec.configure do |config|
  config.include Motor2UnderstandingHelpers
  config.before do
    allow_any_instance_of(Motor2::Understanding).to receive(:call).and_return(nil) # rubocop:disable RSpec/AnyInstance
  end
end

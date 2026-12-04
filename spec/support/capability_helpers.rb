# frozen_string_literal: true

# Plan-Organizador-Sectores — las capacidades generales no se apagan desde la cuenta. Para probar que el código
# respeta su capacidad, se marca como «planned» (no disponible) solo durante la prueba.
module CapabilityHelpers
  def capability_off(key)
    catalog = Kontrolya::Capabilities::CATALOG
    stub_const('Kontrolya::Capabilities::CATALOG', catalog.merge(key.to_s => catalog[key.to_s].merge('status' => 'planned')))
  end
end

RSpec.configure { |config| config.include CapabilityHelpers }

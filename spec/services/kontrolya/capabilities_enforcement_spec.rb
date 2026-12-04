# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores §8 — cada capacidad del sector se respeta de verdad, no solo en el menú: el servidor (o
# su proceso) la revisa y la pantalla también (menú, ruta o componente). Una capacidad nueva sin esto hace fallar
# esta prueba.
RSpec.describe Kontrolya::Capabilities do
  # Sin pantalla propia en el panel: se respeta en la liga pública del cliente (/servicio) y en los avisos.
  let(:no_screen) { %w[portals] }

  def grep(globs, pattern)
    files = Dir.glob(globs.map { |g| Rails.root.join(g).to_s }).grep_v(/_\d{8}/)
    files.select { |f| File.read(f).match?(pattern) }
  end

  described_class.switchable_keys.each do |key|
    it "#{key}: el servidor y la pantalla la revisan" do
      server = grep(%w[app/**/*.rb app/views/**/*.erb], /capability\?\(:#{key}\)|requires_capability :#{key}\b/)
      expect(server).not_to be_empty, "#{key}: ningún controlador, servicio o proceso pregunta capability?(:#{key})"
      next if no_screen.include?(key)

      screen = grep(%w[app/javascript/dashboard/**/*.{js,vue}], /capability: '#{key}'|: '#{key}',|'#{key}'\s*\)/)
      expect(screen).not_to be_empty, "#{key}: ni el menú ni una ruta ni una pantalla la revisan"
    end
  end
end

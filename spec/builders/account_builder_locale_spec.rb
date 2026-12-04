# frozen_string_literal: true

require 'rails_helper'

# Idioma de la cuenta nueva (2026-12-04): el del sistema operativo que manda la pantalla (es o en); si no llega
# o es otro, español.
RSpec.describe AccountBuilder do
  def build(locale)
    described_class.new(account_name: 'Ferretería Norte', email: "dueno#{SecureRandom.hex(4)}@example.com",
                        user_full_name: 'Dueño', user_password: 'Password1!', locale: locale).perform.last
  end

  it 'sistema en inglés: la cuenta nace en inglés' do
    expect(build(:en).locale).to eq('en')
  end

  it 'sistema en español: en español' do
    expect(build(:es).locale).to eq('es')
  end

  it 'sin idioma o con otro: en español' do
    expect(build(nil).locale).to eq('es')
    expect(build(:fr).locale).to eq('es')
  end
end

require 'rails_helper'

# docs/dali_terceros_y_correo_plan.md §9: que cambie la contraseña que escribió se dice siempre.
RSpec.describe PortalCommunity::SharedPassword do
  around { |example| I18n.with_locale(:es) { example.run } }

  def notice(text, answer = 'Usa una contraseña de aplicación.') = described_class.notice(text, answer)

  it 'la reconoce, sin repetirla' do
    ['conéctame rosa@yahoo.com, la contraseña es Perrito2026', 'contraseña: abcd1234', 'mi contraseña de aplicación xkcd99ab',
     'password=Hola.123'].each do |text|
      expect(notice(text)).to include('cámbiala')
      expect(notice(text)).not_to match(/Perrito|abcd|xkcd|Hola/)
    end
  end

  it 'no se confunde, ni lo dice dos veces' do
    ['la contraseña es incorrecta', 'una contraseña de 8 caracteres', '¿cuál contraseña uso?', 'la clave del producto es ABC12345'].each do |text|
      expect(notice(text)).to be_nil
    end
    expect(notice('la contraseña es Perrito2026', 'Cámbiala, porque ya quedó en este chat.')).to be_nil
  end
end

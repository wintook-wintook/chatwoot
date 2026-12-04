# Módulos de Kontrolya (2026-12-03). Para que a ninguna cuenta de antes le cambie lo que ve:
#   1. lo que a cada cuenta le prendía o apagaba su sector se guarda como elección de la empresa (el sector ya no
#      decide; queda guardado para las recetas por giro de después);
#   2. quedan registrados los módulos de los que ya usaba alguna capacidad (prendidos); los demás, apagados.
# Las cuentas nuevas nacen sin módulos.
class GrandfatherKontrolyaModules < ActiveRecord::Migration[7.0]
  def up
    Account.find_each do |account|
      freeze_sector_choices(account)
      Kontrolya::Modules.new(account.reload).grandfather!
    end
  end

  def down; end

  private

  # Lo que elegía (empresa o sector), sin bandera ni dependencias: esas siguen decidiendo solas.
  def freeze_sector_choices(account)
    before = Kontrolya::Capabilities.new(account, ignore_modules: true, by_sector: true)
    chosen = Kontrolya::Capabilities.switchable_keys.index_with { |key| before.send(:chosen?, key) }
    attrs = account.custom_attributes.to_h
    kontrolya = attrs[Kontrolya::Capabilities::KEY].to_h
    account.update_columns(custom_attributes: attrs.merge(Kontrolya::Capabilities::KEY => kontrolya.merge('capabilities' => chosen))) # rubocop:disable Rails/SkipsModelValidations
  end
end

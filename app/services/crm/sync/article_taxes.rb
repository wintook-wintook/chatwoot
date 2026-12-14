# frozen_string_literal: true

# CrmZeus S2 — impuestos y retenciones del artículo (master2 `addArtTaxes`). El ERP solo trae porcentajes: se busca el
# impuesto de la cuenta con ese porcentaje y, si no hay, se crea («IVA 18 %», «Ret. IVA 5 %»).
class Crm::Sync::ArticleTaxes
  DEFAULT = 16 # IMPUESTO_DEFAULT de la pantalla de master2: el artículo sin impuestos lleva IVA 16 %

  def initialize(account)
    @account = account
  end

  # El primero es el principal; los demás, adicionales. Si el ERP lo marca exento, el principal es «Exento» (master2 no lo
  # ve y le pone IVA 16 %; decisión del usuario).
  def attributes(row)
    taxes = percents(row['taxes'], 'El artículo no debe tener 2 impuestos iguales.')
    withholdings = percents(row['withholdings'], 'El artículo no debe tener 2 retenciones iguales.')
    taxes = [DEFAULT.to_d] if taxes.empty? && !row['exempt']
    ids = taxes.map { |percent| rate(:transfer, 'IVA', percent).id }
    ids.unshift(exempt_rate.id) if row['exempt']
    main, *extra = ids
    { tax_rate_id: main, extra_tax_rate_ids: extra,
      withholding_rate_ids: withholdings.map { |percent| rate(:withholding, 'Ret. IVA', percent).id } }
  end

  private

  def exempt_rate
    @account.tax_rates.transfer.where(exempt: true).order(active: :desc, id: :asc).first ||
      @account.tax_rates.create!(name: 'Exento', exempt: true)
  end

  def percents(values, duplicated)
    list = Array(values).map { |value| value.to_s.to_d }.select(&:positive?)
    raise Crm::Sync::Error, duplicated if list.uniq.size != list.size

    list
  end

  # A 2 decimales: el ERP guarda 10.67 y Wintook 10.6667. Si hay varios con el mismo porcentaje, gana el IVA.
  def rate(kind, prefix, percent)
    same = @account.tax_rates.where(kind: kind, exempt: false).order(:id).select { |item| item.percent.round(2) == percent.round(2) }
    same.min_by { |item| item.name.start_with?(prefix) ? 0 : 1 } ||
      @account.tax_rates.create!(kind: kind, percent: percent, name: "#{prefix} #{percent.to_s('F').delete_suffix('.0')} %")
  end
end

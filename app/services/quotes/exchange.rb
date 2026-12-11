# frozen_string_literal: true

# Tipo de cambio en la cotización (2026-12-08). Un tipo por moneda extranjera: cuántos de la moneda LOCAL vale uno
# (Catálogo › Monedas, «tipo de cambio fijo», capturado a mano). La cotización guarda los suyos en exchange_rates y se
# pueden ajustar ahí (quien tiene «Cambiar precios»); si no, valen los del catálogo.
#   Quotes::Exchange.convert(account, 1000, 'MXN', 'USD', rates) → 57.14 (con USD 17.5) · nil si falta un tipo
module Quotes::Exchange
  module_function

  def local_code(account)
    CrmCurrency.where(account_id: account.id, is_local: true).where.not(iso_code: nil).pick(:iso_code) ||
      CaseSetting.for_account(account).default_currency.to_s.upcase
  end

  # { 'USD' => 17.5 } de las monedas extranjeras activas con tipo de cambio en el catálogo.
  def catalog_rates(account)
    CrmCurrency.where(account_id: account.id, is_local: false, active: true).where.not(iso_code: nil).where.not(fixed_exchange_rate: nil)
               .pluck(:iso_code, :fixed_exchange_rate).to_h { |code, rate| [code.upcase, rate.to_d] }
  end

  # Los de la cotización mandan sobre los del catálogo.
  def rates_for(quote)
    catalog_rates(quote.account).merge(clean(quote.exchange_rates))
  end

  def clean(rates)
    rates.to_h.each_with_object({}) do |(code, rate), out|
      value = rate.to_s.to_d
      out[code.to_s.upcase] = value if code.to_s.match?(/\A[A-Za-z]{3}\z/) && value.positive?
    end
  end

  def convert(account, amount, from, to, rates)
    local = local_code(account)
    from = from.to_s.upcase.presence || local
    to = to.to_s.upcase.presence || local
    return amount.to_d if from == to

    from_rate = rate(from, local, rates)
    to_rate = rate(to, local, rates)
    from_rate && to_rate ? (amount.to_d * from_rate / to_rate).round(2) : nil
  end

  def rate(code, local, rates) = code == local ? 1 : rates[code]
end

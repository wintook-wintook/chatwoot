# Migración CRM Zeus — las monedas del catálogo (crm_currencies, las mismas de CRM Zeus y de la organización) para el
# producto y su precio por lista. El producto guarda la moneda (currency_id) y una copia de su código ISO (currency).
#
#   CatalogCurrencies.ensure!(account)          la cuenta sin monedas recibe la suya (la de Parámetros de ventas),
#                                               local y predeterminada
#   CatalogCurrencies.for_code(account, 'USD')  la moneda con ese código; la crea si no existe (importar CSV, API)
#   CatalogCurrencies.default_for(account)      la predeterminada (o la local) con código ISO
module CatalogCurrencies
  NAMES = { 'MXN' => ['Peso mexicano', 'PESOS'], 'USD' => ['Dólar estadounidense', 'DÓLARES'], 'EUR' => %w[Euro EUROS] }.freeze

  module_function

  def ensure!(account)
    return if scope(account).exists?

    account.with_lock { create_for(account, CaseSetting.for_account(account).default_currency, local: true) unless scope(account).exists? }
  end

  def for_code(account, code)
    code = code.to_s.strip.upcase
    return unless code.match?(/\A[A-Z]{3}\z/)

    scope(account).where(iso_code: code).order(active: :desc, id: :asc).first || create_for(account, code)
  end

  def default_for(account)
    ensure!(account)
    with_code = scope(account).active.where.not(iso_code: nil)
    with_code.find_by(is_default: true) || with_code.find_by(is_local: true) || with_code.order(:id).first
  end

  def scope(account) = CrmCurrency.where(account_id: account.id)

  def create_for(account, code, local: false)
    name, words = NAMES.fetch(code, [code, nil])
    name = code if scope(account).exists?(['LOWER(name) = ?', name.downcase])
    CrmCurrency.create!(account_id: account.id, name: name, iso_code: code, symbol: code == 'EUR' ? '€' : '$',
                        amount_in_words: words, is_local: local, is_default: local)
  end
end

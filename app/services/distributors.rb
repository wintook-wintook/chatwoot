# frozen_string_literal: true

# Rol «Distribuidor» (2026-12-03). Vende como el vendedor pero más cerrado (lista blanca acordada con el usuario):
#   - cotiza solo productos del catálogo, al precio de SU lista (la del usuario, o la primera marcada «Para
#     distribuidores»); desde 2026-12-08 busca todo el catálogo: lo que no está en su lista va al precio de venta del
#     catálogo (o $0 si no tiene); no cambia el precio, la condición de pago, la condición general ni a quién se le asigna;
#     el descuento sí es libre. No ve el costo ni las otras listas.
#   - el formato sí lo elige (2026-12-08); en las cotizaciones de un distribuidor la variable «costo» de las
#     columnas calculadas sale «—» (quote?), para que ningún formato le enseñe el costo.
#   - no entra a Catálogos; en Clientes no convierte a cliente, no importa ni exporta, y no cambia la condición de
#     pago, el límite de crédito, la tarifa ni el vendedor responsable.
# El menú y las rutas los esconde el frontend (accessHelper `notDistributor`); aquí lo cumple el servidor y Dali.
module Distributors
  module_function

  QUOTE_LOCKED = %i[payment_term_id general_condition_id price_list_id assignee_id].freeze
  ORGANIZATION_LOCKED = %i[payment_term_id credit_limit hourly_rate owner_id currency_id].freeze

  # Las pantallas que no abre (claves de config/assistant/pages.json), igual que DISTRIBUTOR_BLOCKED de
  # accessHelper.js y sin nada de Catálogos. Las usa Mi capacitación (Academy::Reach) para no enseñarle lo que no abre.
  # Al cambiar una, cambiar la otra.
  BLOCKED_PAGES = %w[business_summary task_reports agent_tester contact_funnel route_today travel_expenses collections
                     billable_hours contracts obligations_board unit_inventory survey_results canned_responses].freeze

  def blocked_page?(page)
    BLOCKED_PAGES.include?(page.to_s) || Assistant::Pages.label(page).to_s.start_with?('Catálogos')
  end

  def lists(account) = CrmLookup.where(account_id: account.id, kind: :price_list, active: true)

  # Su lista: la que le asignaron (si sigue activa) o la primera marcada «Para distribuidores».
  def price_list_id(account_user)
    available = lists(account_user.account)
    id = account_user.price_list_id
    return id if id && available.exists?(id: id)

    available.where(for_distributors: true).order(:position, :name).pick(:id)
  end

  # Un renglón de su cotización: solo del catálogo y con el precio de su lista (el descuento lo pone él). Si puede
  # cambiar el precio de ese producto («Precio variable» o «Cambiar precios» en su rol: Quotes::PriceGuard, con su
  # grant) se queda el precio que escribió.
  # quote: para convertir a su moneda con su tipo de cambio (Quotes::Exchange).
  def item_attrs(account, list_id, attrs, grant: nil, quote: nil)
    attrs = attrs.to_h.symbolize_keys
    item = account.catalog_items.find_by(id: attrs[:catalog_item_id])
    raise ArgumentError, I18n.t('distributors.only_catalog') unless item

    return attrs if grant && attrs[:unit_price].present? && Quotes::PriceGuard.can_change?(grant, item)

    price = item.quote_unit_price(list_price(item, list_id))
    price = Quotes::PriceGuard.fixed_price(item, list_id, quote: quote) if quote
    attrs.merge(unit_price: price)
  end

  # El precio de su lista o, si el producto no está en ella (o no tiene lista), el de venta del catálogo (0 si no hay).
  def list_price(item, list_id)
    row = list_id && item.list_prices.find_by(price_list_id: list_id)
    (row ? row.price : item.price).to_d
  end

  # Lo que puede mandar de la cotización (lo bloqueado se ignora). Su lista SIEMPRE es la configurada en su cuenta
  # (2026-12-08: también al editar una que traía otra o ninguna); al crearla, además, queda como responsable.
  def quote_params(params, account_user, creating:)
    allowed = params.to_h.symbolize_keys.except(*QUOTE_LOCKED).merge(price_list_id: price_list_id(account_user))
    (creating ? allowed.merge(assignee_id: account_user.user_id) : allowed).with_indifferent_access
  end

  # ¿La cotización es de un distribuidor (su vendedor tiene ese rol en la cuenta)?
  def quote?(quote)
    return false unless quote.assignee_id

    AccountUser.joins(:access_role)
               .exists?(account_id: quote.account_id, user_id: quote.assignee_id, access_roles: { key: 'distributor' })
  end

  def organization_params(params) = params.to_h.symbolize_keys.except(*ORGANIZATION_LOCKED)
end

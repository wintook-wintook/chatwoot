# Migración CRM Zeus — lo de CRM Zeus pasa a las tablas de Kontrolya (con el nombre que usa la sincronización con
# Microsip). Lo de Zeus NO se pasa ni se borra: si ya hay organizaciones con domicilio o artículos de Zeus, se detiene.
#
# 1. Organizaciones
#   Migración CRM Zeus F1 — la organización de Kontrolya recibe los campos de la de CRM Zeus (con el nombre que usa la
#   sincronización con Microsip) y se conecta a sus subcatálogos (crm_lookups, crm_currencies) y domicilios
#   (crm_organization_addresses). El giro de texto pasa al catálogo y se quita. Las condiciones de pago de Kontrolya
#   ganan pronto pago y parcialidades. Lo que Kontrolya ya tenía con otro nombre se queda (name, phone_number, stage,
#   owner_id = vendedor, payment_term_id); la sincronización traduce esos pocos.
#
# 2. Artículos → productos y servicios (catalog_items)
#   Migración CRM Zeus — artículos: el producto de Kontrolya (catalog_items) recibe los campos del artículo de CRM Zeus con
#   el nombre que usa la sincronización con Microsip. Lo que Kontrolya ya tenía con otro nombre se queda: sku = clave,
#   catalog_unit = unidad, catalog_category = línea (con su grupo como categoría padre), tax_rate = impuesto principal.
#
#     status / suspended_on / suspension_reason   ESTATUS de Microsip; `active` se queda y sigue al estatus (B = inactivo)
#     catalog_status / cataloged_at                «por catalogar»: lo que nace en una cotización hasta que se revisa
#     is_stockable / is_kit                        inventariable y kit (sus componentes en catalog_item_components)
#     purchase_unit / purchase_unit_content / unit_weight   unidad de compra, contenido y peso
#     notes                                        notas internas (description es la que ve el cliente)
#     extra_tax_rate_ids                           impuestos trasladados además del principal (IEPS…), como en Zeus
#     catalog_item_prices                          precio por lista de precios (crm_lookups kind price_list)
#
#   La cotización elige su lista (quotes.price_list_id); la partida guarda sus impuestos adicionales y, si es kit, sus
#   componentes desglosados (quote_items.extra_taxes / components). Los artículos de Zeus NO se pasan: si hay, se detiene.
#
# 3. Monedas
#   Migración CRM Zeus — la moneda del producto y de su precio por lista sale del catálogo de monedas de Zeus
#   (crm_currencies, el mismo de la organización). `currency` (el código ISO) se queda como copia: cotizaciones,
#   contratos, Dali y agentes lo siguen leyendo. Cada código que ya usan los productos se vuelve una moneda de la cuenta
#   (si no existe); en una cuenta sin monedas, la MXN queda como local y predeterminada.
class AbsorbCrmZeus < ActiveRecord::Migration[7.0] # rubocop:disable Metrics/ClassLength -- organizaciones, artículos y monedas en una sola migración
  LOOKUPS = %i[customer_type rating industry origin zone collector].freeze
  INDUSTRY_KIND = 3 # CrmLookup.kinds['industry']
  NAMES = { 'MXN' => ['Peso mexicano', 'PESOS'], 'USD' => ['Dólar estadounidense', 'DÓLARES'], 'EUR' => %w[Euro EUROS] }.freeze

  def up
    absorb_organizations
    absorb_articles
    link_currencies
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def absorb_organizations
    add_zeus_columns
    add_zeus_indexes_and_keys
    move_industry_to_catalog
    remove_column :organizations, :industry
    repoint_addresses
    add_payment_term_installments
  end

  def absorb_articles
    check_no_zeus_articles
    add_article_columns
    fill_from_current_data
    make_names_unique
    create_components
    create_prices
    add_quote_columns
  end

  def link_currencies
    create_missing_currencies
    execute(link_sql('catalog_items'))
  end

  def add_zeus_columns
    change_table :organizations, bulk: true do |t|
      t.string :key, limit: 20
      t.string :legal_name, limit: 100
      t.string :email
      t.string :invoice_email
      t.string :cfdi_use, limit: 4
      t.string :sat_payment_form, limit: 3
      t.boolean :charge_taxes, default: true, null: false
      t.boolean :withholds_taxes, default: false, null: false
      t.decimal :credit_limit, precision: 14, scale: 2, default: '0.0', null: false
      t.bigint :currency_id
      t.string :status, limit: 1, default: 'A', null: false # letras de ESTATUS de Microsip
      t.date :suspended_on
      t.string :suspension_reason, limit: 250
      t.boolean :respect_seller, default: false, null: false # «seller» = owner_id en Kontrolya
      LOOKUPS.each { |lookup| t.bigint :"#{lookup}_id" }
      t.bigint :created_by_id
      t.bigint :updated_by_id
    end
  end

  def add_zeus_indexes_and_keys
    add_index :organizations, 'account_id, lower((key)::text)', unique: true, where: '(key IS NOT NULL)',
                                                                name: 'index_organizations_unique_key'
    # Nombre único por cuenta, salvo «público en general» (kind 1), que se repite por contacto.
    add_index :organizations, 'account_id, lower((name)::text)', unique: true, where: '(kind = 0)',
                                                                 name: 'index_organizations_unique_company_name'
    add_foreign_key :organizations, :crm_currencies, column: :currency_id, on_delete: :nullify
    LOOKUPS.each { |lookup| add_foreign_key :organizations, :crm_lookups, column: :"#{lookup}_id", on_delete: :nullify }
    add_foreign_key :organizations, :users, column: :created_by_id, on_delete: :nullify
    add_foreign_key :organizations, :users, column: :updated_by_id, on_delete: :nullify
  end

  # Cada giro distinto (por cuenta, sin importar mayúsculas) se vuelve una opción de «Giro».
  def move_industry_to_catalog
    execute(<<~SQL.squish)
      INSERT INTO crm_lookups (account_id, kind, name, is_default, position, active, created_at, updated_at)
      SELECT DISTINCT ON (o.account_id, lower(trim(o.industry))) o.account_id, #{INDUSTRY_KIND}, left(trim(o.industry), 100),
             false, 0, true, now(), now()
      FROM organizations o
      WHERE trim(coalesce(o.industry, '')) <> ''
        AND NOT EXISTS (SELECT 1 FROM crm_lookups l WHERE l.account_id = o.account_id AND l.kind = #{INDUSTRY_KIND}
                        AND lower(l.name) = lower(left(trim(o.industry), 100)))
    SQL
    execute(<<~SQL.squish)
      UPDATE organizations o SET industry_id = l.id
      FROM crm_lookups l
      WHERE l.account_id = o.account_id AND l.kind = #{INDUSTRY_KIND}
        AND lower(l.name) = lower(left(trim(o.industry), 100))
    SQL
  end

  # La tabla de domicilios de Zeus pasa a ser de la organización de Kontrolya. Las organizaciones de Zeus NO se pasan
  # (solo se actualiza la estructura): si ya hay domicilios de Zeus, se detiene en vez de borrarlos.
  def repoint_addresses
    count = select_value('SELECT COUNT(*) FROM crm_organization_addresses').to_i
    raise "Hay #{count} domicilios de organizaciones de CRM Zeus: revisarlos antes de migrar (no se borran)." if count.positive?

    remove_foreign_key :crm_organization_addresses, :crm_organizations, column: :organization_id
    add_foreign_key :crm_organization_addresses, :organizations, column: :organization_id, on_delete: :cascade
  end

  def add_payment_term_installments
    change_table :payment_terms, bulk: true do |t|
      t.decimal :early_payment_discount_percent, precision: 5, scale: 2, default: '0.0', null: false
      t.integer :early_payment_days, default: 0, null: false
    end
    create_table :payment_term_installments do |t|
      t.references :account, null: false, foreign_key: true
      t.references :payment_term, null: false, foreign_key: { on_delete: :cascade }
      t.integer :days, default: 0, null: false
      t.decimal :percent, precision: 5, scale: 2, default: '100.0', null: false
      t.integer :position, default: 0, null: false
      t.timestamps
    end
  end

  def check_no_zeus_articles
    count = select_value('SELECT COUNT(*) FROM crm_articles').to_i
    raise "Hay #{count} artículos de CRM Zeus: revisarlos antes de migrar (no se pasan ni se borran)." if count.positive?
  end

  def add_article_columns
    change_table :catalog_items, bulk: true do |t|
      t.string :status, limit: 1, default: 'A', null: false
      t.date :suspended_on
      t.string :suspension_reason, limit: 250
      t.integer :catalog_status, default: 1, null: false
      t.datetime :cataloged_at
      t.boolean :is_stockable, default: true, null: false
      t.boolean :is_kit, default: false, null: false
      t.string :purchase_unit, limit: 20
      t.decimal :purchase_unit_content, precision: 18, scale: 5, default: '1.0', null: false
      t.decimal :unit_weight, precision: 18, scale: 5, default: '0.0', null: false
      t.text :notes
      t.bigint :extra_tax_rate_ids, array: true, default: [], null: false
      t.bigint :created_by_id
      t.bigint :updated_by_id
      t.references :currency, foreign_key: { to_table: :crm_currencies, on_delete: :nullify }
    end
    add_article_indexes_and_keys
  end

  def add_article_indexes_and_keys
    add_index :catalog_items, %i[account_id catalog_status]
    add_foreign_key :catalog_items, :users, column: :created_by_id, on_delete: :nullify
    add_foreign_key :catalog_items, :users, column: :updated_by_id, on_delete: :nullify
  end

  # Los inactivos quedan con estatus B; los servicios no son inventariables.
  def fill_from_current_data
    execute("UPDATE catalog_items SET status = 'B' WHERE active = false")
    execute('UPDATE catalog_items SET is_stockable = false WHERE kind = 1')
    execute('UPDATE catalog_items SET cataloged_at = created_at')
  end

  # Nombre único por cuenta (sin importar mayúsculas), como en Zeus. Si ya hay repetidos, al segundo en adelante se le
  # agrega su número para no detener la migración.
  def make_names_unique
    execute(<<~SQL.squish)
      UPDATE catalog_items c SET name = left(c.name, 190) || ' (' || c.id || ')'
      FROM (SELECT id, row_number() OVER (PARTITION BY account_id, lower(trim(name)) ORDER BY id) AS n FROM catalog_items) d
      WHERE d.id = c.id AND d.n > 1
    SQL
    add_index :catalog_items, 'account_id, lower((name)::text)', unique: true, name: 'index_catalog_items_unique_name'
  end

  def create_components
    create_table :catalog_item_components do |t|
      t.references :account, null: false, foreign_key: true
      t.references :kit, null: false, foreign_key: { to_table: :catalog_items, on_delete: :cascade }
      t.references :component, null: false, foreign_key: { to_table: :catalog_items, on_delete: :cascade }
      t.decimal :quantity, precision: 18, scale: 5, default: '1.0', null: false
      t.boolean :replaceable, default: false, null: false
      t.boolean :units_editable, default: false, null: false
      t.integer :position, default: 0, null: false
      t.timestamps
    end
    add_index :catalog_item_components, %i[kit_id component_id], unique: true
  end

  def create_prices
    create_table :catalog_item_prices do |t|
      t.references :account, null: false, foreign_key: true
      t.references :catalog_item, null: false, foreign_key: { on_delete: :cascade }
      t.references :price_list, null: false, foreign_key: { to_table: :crm_lookups, on_delete: :cascade }
      t.decimal :price, precision: 14, scale: 2, default: '0.0', null: false
      t.string :currency, limit: 3
      t.references :currency, foreign_key: { to_table: :crm_currencies, on_delete: :nullify }
      t.timestamps
    end
    add_index :catalog_item_prices, %i[catalog_item_id price_list_id], unique: true
  end

  def add_quote_columns
    add_reference :quotes, :price_list, foreign_key: { to_table: :crm_lookups, on_delete: :nullify }
    change_table :quote_items, bulk: true do |t|
      t.jsonb :extra_taxes, default: [], null: false
      t.jsonb :components, default: [], null: false
    end
  end

  def create_missing_currencies
    rows = select_rows(<<~SQL.squish)
      SELECT DISTINCT c.account_id, c.currency,
             NOT EXISTS (SELECT 1 FROM crm_currencies x WHERE x.account_id = c.account_id) AS first
      FROM (SELECT account_id, currency FROM catalog_items) c
      WHERE c.currency IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM crm_currencies x WHERE x.account_id = c.account_id AND x.iso_code = c.currency)
    SQL
    rows.each { |account_id, code, first| insert_currency(account_id, code, first && code == 'MXN') }
  end

  def insert_currency(account_id, code, local)
    name, words = NAMES.fetch(code, [code, nil])
    name = code if select_value("SELECT 1 FROM crm_currencies WHERE account_id = #{account_id.to_i} AND lower(name) = #{quote(name.downcase)}")
    execute(<<~SQL.squish)
      INSERT INTO crm_currencies (account_id, name, iso_code, symbol, amount_in_words, is_local, is_default, active, created_at, updated_at)
      VALUES (#{account_id.to_i}, #{quote(name)}, #{quote(code)}, #{quote(code == 'EUR' ? '€' : '$')}, #{quote(words)},
              #{local}, #{local}, true, now(), now())
    SQL
  end

  def link_sql(table)
    <<~SQL.squish
      UPDATE #{table} t SET currency_id = x.id
      FROM (SELECT DISTINCT ON (account_id, iso_code) id, account_id, iso_code FROM crm_currencies ORDER BY account_id, iso_code, id) x
      WHERE x.account_id = t.account_id AND x.iso_code = t.currency
    SQL
  end

  def quote(value) = connection.quote(value)
end

# Migración CRM Zeus — como en Zeus, el precio del producto es el de la lista predeterminada. Cada cuenta con productos
# recibe su «Precio de lista» predeterminada (o se marca la que ya se llame así) y cada producto con precio, su
# renglón en esa lista con su precio y moneda de hoy (no se pierde ningún precio).
class DefaultPriceListForCatalogItems < ActiveRecord::Migration[7.0]
  PRICE_LIST = 7 # CrmLookup.kinds[:price_list]

  def up
    select_values('SELECT DISTINCT account_id FROM catalog_items').each do |account_id|
      list_id = default_list(account_id)
      execute(<<~SQL.squish)
        INSERT INTO catalog_item_prices (account_id, catalog_item_id, price_list_id, price, currency, currency_id, created_at, updated_at)
        SELECT ci.account_id, ci.id, #{list_id}, ci.price, ci.currency, ci.currency_id, NOW(), NOW()
        FROM catalog_items ci
        WHERE ci.account_id = #{account_id.to_i} AND ci.price IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM catalog_item_prices p WHERE p.catalog_item_id = ci.id AND p.price_list_id = #{list_id})
      SQL
    end
  end

  def down; end

  private

  def default_list(account_id)
    account = account_id.to_i
    found = select_value("SELECT id FROM crm_lookups WHERE account_id = #{account} AND kind = #{PRICE_LIST} AND is_default AND active " \
                         'ORDER BY id LIMIT 1')
    return found if found

    named = select_value("SELECT id FROM crm_lookups WHERE account_id = #{account} AND kind = #{PRICE_LIST} " \
                         "AND LOWER(name) = 'precio de lista' LIMIT 1")
    return update_default(named) if named

    select_value(<<~SQL.squish)
      INSERT INTO crm_lookups (account_id, kind, name, is_default, position, active, created_at, updated_at)
      VALUES (#{account}, #{PRICE_LIST}, 'Precio de lista', TRUE, 0, TRUE, NOW(), NOW()) RETURNING id
    SQL
  end

  def update_default(id)
    execute("UPDATE crm_lookups SET is_default = TRUE, active = TRUE WHERE id = #{id.to_i}")
    id
  end
end

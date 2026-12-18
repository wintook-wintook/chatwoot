# frozen_string_literal: true

# Tablero de control (Plan-Informes-BI, 2026-12-11).
namespace :bi do
  desc 'Pone el costo del catálogo a las partidas de cotización que no lo tienen (el costo de hoy: es aproximado)'
  task backfill_costs: :environment do
    scope = QuoteItem.where(unit_cost: nil).where.not(catalog_item_id: nil).joins(:catalog_item).where.not(catalog_items: { cost: nil })
    count = scope.update_all('unit_cost = catalog_items.cost') # rubocop:disable Rails/SkipsModelValidations
    puts "Partidas con costo: #{count}"
  end

  desc 'Toma hoy la foto de las métricas de foto de una cuenta (ACCOUNT_ID) o de todas las que usan el Tablero de control'
  task snapshot: :environment do
    accounts = ENV['ACCOUNT_ID'] ? Account.where(id: ENV['ACCOUNT_ID']) : Bi::Snapshots.accounts
    accounts.each { |account| Bi::Snapshots.take!(account) }
    puts "Fotos tomadas: #{accounts.size} cuenta(s)"
  end
end

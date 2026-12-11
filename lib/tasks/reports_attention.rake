# Informes de conversaciones (2026-12-07): recalcula los tiempos de atención con las reglas nuevas
# (Reports::RebuildEvents). Una vez al desplegar:
#   rake reports:rebuild_attention          # últimos 90 días, todas las cuentas
#   rake reports:rebuild_attention[30,12]   # 30 días, solo la cuenta 12
namespace :reports do
  desc 'Recalcula primera respuesta, tiempo de respuesta y resolución con las reglas nuevas'
  task :rebuild_attention, %i[days account_id] => :environment do |_task, args|
    since = (args[:days].presence || 90).to_i.days.ago
    accounts = args[:account_id].present? ? Account.where(id: args[:account_id]) : Account.all
    accounts.find_each do |account|
      result = Reports::RebuildEvents.new(account, since: since).call
      puts "Cuenta #{account.id}: #{result[:responses]} respuestas, #{result[:resolutions]} resoluciones"
    end
  end
end

# frozen_string_literal: true

namespace :client_files do
  desc 'Expediente del cliente: mete los archivos que ya había (todas las cuentas o ACCOUNT_ID=…)'
  task backfill: :environment do
    accounts = ENV['ACCOUNT_ID'].present? ? Account.where(id: ENV['ACCOUNT_ID']) : Account.all
    accounts.find_each do |account|
      added = ClientFiles::Backfill.new(account).call
      puts "#{account.id} #{account.name}: #{added} archivos" if added.positive?
    end
  end
end

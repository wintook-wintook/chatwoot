# frozen_string_literal: true

# Revisión con IA real antes y después de cambiar una habilidad del motor (lib/motor2_live_checks.rb, se carga solo). Todo en una
# transacción que se deshace: no queda nada ni se manda nada a nadie. Cuesta llamadas a OpenAI: se corre a mano.
#
#   bundle exec rake "motor2:revision[1]"                 # cuenta 1, todas las pláticas
#   bundle exec rake "motor2:revision[1,campanas]"        # solo un grupo: prospectos | clientes | campanas
namespace :motor2 do
  desc 'Pláticas fijas con IA real por agente, con revisiones (antes y después de cambiar una habilidad)'
  task :revision, %i[account_id only] => :environment do |_t, args|
    abort 'En producción no: corre en el servidor de pruebas.' if Rails.env.production? && ENV['FORCE'].blank?

    ActiveJob::Base.queue_adapter = :test
    ok = Motor2LiveChecks.new(Account.find(args[:account_id]), only: args[:only]).call
    exit(1) unless ok
  end
end

# frozen_string_literal: true

# Pláticas de prueba del Motor 2.0 (config/motor2/platicas.yml) contra un agente listo, con la IA real: cada plática se
# corre con la plática guiada APAGADA y PRENDIDA (Motor2::Guided) y se comparan. Todo en una transacción que se deshace.
#
#   bundle exec rake "motor2:platicas[4539]"            # todas
#   bundle exec rake "motor2:platicas[4539,que_me_ofreces]"
MOTOR2_GUIDED_RUNS = [false, true].freeze

namespace :motor2 do
  desc 'Pláticas de prueba del Motor 2.0 (plática guiada apagada vs prendida)'
  task :platicas, %i[agent_id only] => :environment do |_t, args|
    ActiveJob::Base.queue_adapter = :test
    agent = TrackingTemplate.find(args[:agent_id])
    all = YAML.load_file(Rails.root.join('config/motor2/platicas.yml'))
    all = all.slice(args[:only]) if args[:only].present?
    all.each do |name, turns|
      puts "\n######## #{name}"
      MOTOR2_GUIDED_RUNS.each do |guided|
        ActiveRecord::Base.transaction do
          Motor2::Guided.set!(agent.account, guided)
          talk = Motor2::PlaticaRun.new(agent.reload, turns).call
          puts Motor2::PlaticaRun.report(talk, guided ? 'GUIADA' : 'ANTES')
          raise ActiveRecord::Rollback
        end
      end
    end
  end
end

# frozen_string_literal: true

# Revisión con IA real del Motor 2.0 (2026-12-15, docs/vault-tickets/implementacion/Habilidades-del-motor.md, regla 5):
# pláticas fijas por agente (config/motor2/revision.yml) que se corren ANTES y DESPUÉS de cambiar una habilidad. Cada
# plática arma su agente y sus datos de prueba (Motor2LiveChecks::Setup) dentro de una transacción que se deshace,
# platica con OpenAI en el chat de prueba (Motor2::Probe: no manda nada a nadie) y revisa cada respuesta
# (Motor2LiveChecks::Checks). La IA no contesta igual cada vez: si algo falla, se corre otra vez antes de concluir.
#
#   bundle exec rake "motor2:revision[1]"                 # cuenta 1, todas
#   bundle exec rake "motor2:revision[1,prospectos]"      # solo un grupo: prospectos | clientes | campanas
class Motor2LiveChecks
  TALKS = 'config/motor2/revision.yml'
  Result = Struct.new(:talk, :turn, :check, :ok, :detail)

  def initialize(account, only: nil, out: $stdout)
    @setup = Setup.new(account)
    @only = only.to_s.presence
    @out = out
    @results = []
  end

  def call
    YAML.load_file(Rails.root.join(TALKS)).each do |talk|
      next if @only && @only != talk['grupo']

      ActiveRecord::Base.transaction do
        run_talk(talk)
        raise ActiveRecord::Rollback
      end
    end
    summary
  end

  private

  def run_talk(talk)
    @out.puts "\n== #{talk['grupo']} · #{talk['nombre']}"
    agent = @setup.call(talk['arma'])
    talking = { messages: agent[:opener] ? [{ role: 'assistant', content: agent[:opener] }] : [], state: {}, replies: [] }
    talk['turnos'].each_with_index do |(text, checks), index|
      turn = say(agent, talking, text)
      said = (turn[:result][:reply].presence || turn[:result][:error] || '(vacía)').to_s.gsub("\n", ' ⏎ ').first(240)
      @out.puts "  #{index + 1}. Cliente: #{text}\n     IA: #{said}"
      judge_all("#{talk['grupo']} · #{talk['nombre']}", index + 1, checks, turn)
    end
  end

  def say(agent, talking, text)
    talking[:messages] << { role: 'user', content: text }
    result = Motor2::Probe.new(agent[:template].reload, messages: talking[:messages], state: talking[:state], campaign: agent[:campaign]).call
    talking[:state] = result[:state] || talking[:state]
    talking[:replies] << result[:reply].to_s
    talking[:messages] << { role: 'assistant', content: result[:reply].to_s.presence || '…' }
    { result: result, state: talking[:state], replies: talking[:replies] }
  end

  def judge_all(talk, number, checks, turn)
    return @out.puts('     ⏭  sin Google Calendar conectado: no se revisa') if checks.include?('needs_calendar') && !@setup.calendar_host

    (checks - ['needs_calendar']).each { |check| judge(talk, number, check, turn) }
  end

  def judge(talk, number, check, turn)
    name, *args = Array(check)
    args = args.map { |a| Setup::LISTS.fetch(a, a) }
    ok, detail = Checks.public_send(name, turn, *args)
    return if ok == :skip

    @results << Result.new(talk, number, name, ok, detail)
    @out.puts "     #{ok ? '✅' : '❌'} #{name}#{" — #{detail}" if detail.present?}"
  end

  def summary
    failed = @results.reject(&:ok)
    @out.puts "\n#{@results.size - failed.size} de #{@results.size} revisiones bien."
    failed.each { |r| @out.puts "  ❌ #{r.talk} · turno #{r.turn}: #{r.check} #{r.detail}" }
    failed.empty?
  end
end

# frozen_string_literal: true

# Una plática de prueba (rake motor2:platicas): corre los mensajes del cliente con Motor2::Probe (la memoria va de un
# turno al siguiente) y mide lo que la plática guiada debe corregir. No guarda nada.
class Motor2::PlaticaRun
  JUDGMENT = Motor2::Skills::ConversationPolish::JUDGMENT
  GREETING = Motor2::Skills::ConversationPolish::GREETING

  def initialize(agent, turns)
    @agent = agent
    @turns = Array(turns).map(&:to_s)
  end

  def call
    history = []
    state = {}
    rows = @turns.map do |text|
      history << { role: 'user', content: text }
      result = Motor2::Probe.new(@agent, messages: history, state: state).call
      state = result[:state]
      reply = (result[:reply] || result[:error]).to_s
      history << { role: 'assistant', content: reply }
      { customer: text, reply: reply, tools: Array(result.dig(:trace, 'tools')).pluck('name') }
    end
    { rows: rows, state: state }
  end

  def self.report(talk, label)
    rows = talk[:rows]
    lines = rows.map { |r| "  > #{r[:customer]}\n  < #{r[:reply].gsub("\n", ' ⏎ ')[0, 300]}\n    [#{r[:tools].uniq.join(', ')}]" }
    "---- #{label}: #{metrics(rows.pluck(:reply), talk[:state]).map { |k, v| "#{k}=#{v}" }.join(' · ')}\n#{lines.join("\n")}"
  end

  def self.metrics(replies, state)
    labels = Array(state['offered_slots']).pluck('texto')
    asked = ->(pattern) { replies.count { |r| r.include?('?') && r.match?(pattern) } }
    { 'listas de horarios' => replies.count { |r| labels.count { |l| r.include?(l) } >= 2 },
      'pidió correo' => asked.call(/correo|e-?mail/i), 'pidió empresa' => asked.call(/empresa/i),
      'volvió a saludar' => replies.drop(1).count { |r| r.match?(GREETING) }, 'juicios' => replies.sum { |r| r.scan(JUDGMENT).size } }
  end
end

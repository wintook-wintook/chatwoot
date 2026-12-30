# Agente de soporte (docs/agente_soporte_plan.md F0). El resultado de UNA revisión (un canal, una campaña…):
#   Support::Report.new(check: 'channel', target: 'Correo soporte', findings: [Support::Finding…])
class Support::Report
  # Temas de las revisiones (capas ①–④ del plan). La firma de un problema empieza por su tema.
  TOPICS = %w[channel message campaign ai_agent account permission screen system automation knowledge files calendar import access
              module_rules conversation scheduled visibility general email_setup integration].freeze
  ORDER = %w[fail warn unknown ok].freeze

  attr_reader :check, :target, :findings

  def initialize(check:, findings:, target: nil)
    @check = check.to_s
    raise ArgumentError, "revisión desconocida: #{@check}" unless TOPICS.include?(@check)

    @target = target.presence
    @findings = findings.map { |finding| finding.is_a?(Support::Finding) ? finding : Support::Finding.from_h(finding) }
  end

  # El peor estado: con un solo «fail», la revisión falla.
  def status = @findings.map(&:status).min_by { |status| ORDER.index(status) } || 'unknown'

  def problems = @findings.select(&:problem?)

  def problem_codes = problems.map(&:code).uniq.sort

  # Para el modelo: primero lo que falla.
  def to_h
    { 'check' => check, 'target' => target, 'status' => status,
      'findings' => @findings.sort_by { |finding| ORDER.index(finding.status) }.map(&:to_h) }.compact
  end
end

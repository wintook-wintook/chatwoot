# Soporte eficiente · F5: la parte del agente de Cobranza («Cobrar solo», su bandeja, su hora y sus plantillas por etapa).
# La usa Support::Checks::Rules::Collections, que trae @account y finding.
module Support::Checks::Rules::CollectionsAgent
  AGENT = 'Agentes IA › el agente de Cobranza'.freeze
  STAGES = { 'preventive' => 'por vencer', 'due' => 'vencido 1–15 días', 'overdue_30' => 'vencido 16–30 días',
             'overdue_60' => 'vencido 31–60 días', 'overdue_plus' => 'vencido más de 60' }.freeze

  private

  def agents
    @agents ||= @account.tracking_templates.where(agent_function: Motor2::Functions::Collections::KEY, archived_at: nil).includes(:inbox).to_a
  end

  def function(agent) = (@functions ||= {})[agent.id] ||= Motor2::Config.new(agent).function

  # Los que de verdad cobran solos: prendidos y con un canal que sirve.
  def working = agents.select { |agent| function(agent).setting(:outreach_on) == true && channel?(agent) }
  def channel?(agent) = agent.inbox.present? && (agent.inbox.whatsapp? || agent.inbox.email?)

  def agent_findings
    if agents.empty?
      return [finding('no_agent', 'fail', 'No tienes el agente de Cobranza: nadie manda los recordatorios',
                      action: 'Actívalo en Agentes listos.', where: 'Agentes listos')]
    end

    agents.flat_map { |agent| [off_finding(agent) || channel_finding(agent) || schedule_finding(agent), *template_findings(agent)] }
  end

  def off_finding(agent)
    return if function(agent).setting(:outreach_on) == true

    finding('off', 'fail', "«#{agent.name}» no tiene prendido «Cobrar solo»",
            detail: 'Contesta a quien escribe, pero no manda recordatorios.', action: 'Prende «Cobrar solo» y elige la hora.', where: AGENT)
  end

  def channel_finding(agent)
    return if channel?(agent)

    finding('no_channel', 'fail', "«#{agent.name}» no tiene una bandeja de WhatsApp o correo",
            action: 'Elígele una para que pueda cobrar.', where: AGENT)
  end

  def schedule_finding(agent)
    options = function(agent)
    days = options.setting(:weekdays_only) == false ? 'todos los días' : 'de lunes a viernes'
    finding('schedule', 'ok', "«#{agent.name}» cobra solo #{days} a las #{options.setting(:send_hour)}:00",
            detail: "Hasta #{options.setting(:max_per_day)} clientes por día; a quien " \
                    "sigue debiendo le escribe cada #{options.setting(:every_days)} días.")
  end

  # WhatsApp: cada etapa necesita su plantilla, y aprobada.
  def template_findings(agent)
    return [] unless agent.inbox&.whatsapp?

    chosen = STAGES.keys.index_with { |stage| function(agent).template_for(stage) }
    bad = chosen.values.compact.uniq - approved_templates(agent.inbox)
    [missing_templates(chosen.select { |_, name| name.nil? }.keys), (bad_templates(bad) if bad.any?)].compact
  end

  def approved_templates(inbox)
    Array(inbox.channel.message_templates).select { |item| item['status'].to_s.casecmp?('approved') }.pluck('name')
  end

  def missing_templates(stages)
    return if stages.empty?

    finding('stages_without_template', 'warn', "Sin plantilla para: #{stages.map { |stage| STAGES[stage] }.join(', ')}",
            detail: 'A los clientes de esas etapas no se les escribe por WhatsApp.',
            action: 'Elige una plantilla aprobada para esas etapas.', where: AGENT)
  end

  def bad_templates(names)
    finding('template_not_approved', 'fail', "No están aprobadas en Meta: «#{names.join('», «')}»",
            detail: 'Con esas plantillas el recordatorio falla.', action: 'Elige otra aprobada, o corrígela y espera su aprobación.', where: AGENT)
  end
end

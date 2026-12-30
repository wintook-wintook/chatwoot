# frozen_string_literal: true

# Asistente (Dali) — agente de soporte · F11 (docs/agente_soporte_plan.md): lo que se deduce de lo que escribió, para
# no depender de que la IA mande cada dato. Salió de la prueba real en dev:
#   - los correos del sistema solo cuando el problema va de eso (si no, tapaban la causa real);
#   - la campaña que nombró aunque la IA no la mande;
#   - los botones «Revisa a fondo» del canal que nombró (WhatsApp → sus bandejas de WhatsApp).
# Se incluye en Assistant::SupportTools.
module Assistant::SupportHints
  SUPPORT_MAX_SUGGESTIONS = 3
  SUPPORT_MAX_LISTED = 60 # un vistazo es una lista («¿qué bandejas tengo?»): completa y con su total
  SYSTEM_MAIL_TOPIC = /aviso|invitaci|contraseñ|notificaci|olvid|correos? del sistema/i
  INBOX_TOPIC = /bandeja|canal|conversaci|mensaje|chat/
  # Canal → cómo sale en el título del hallazgo (config/support/channels.yml, names).
  SUPPORT_CHANNEL_WORDS = {
    /whats ?app/ => 'WhatsApp', /correos?|e?-?mail|gmail|outlook|hotmail|buz[oó]n/ => 'Correo', /telegram/ => 'Telegram',
    /facebook|messenger/ => 'Facebook', /instagram/ => 'Instagram', /tik ?tok/ => 'TikTok', /sms/ => 'SMS', /line/ => 'LINE'
  }.freeze

  # Una revisión sin abrir sesión ni caso (Support::Investigator::DaliChecks). La IA no la puede pedir: no está en SUPPORT_TOOLS.
  def support_report(check, args) = support_brief(support_only_named_channel(support_run(check, args), args))

  private

  def support_problem_text(args) = [args['problem'], turn.to_h[:question]].compact.join(' ')

  def support_mail_topic?(args) = SYSTEM_MAIL_TOPIC.match?(support_problem_text(args))

  # «Mi agente no levanta el caso» lo revisaba como regla de Tickets, y «ya no sabe los precios» solo como fuentes: si habla de su
  # agente (o de lo que sabe), también se ve cómo está armado.
  def support_with_agent(checks, args)
    return checks if checks.empty? || checks.intersect?(%w[ai_agent conversation])
    return checks unless checks.include?('knowledge') || Support::Checks::AgentSetup::AGENT_TALK.match?(support_problem_text(args))

    ['ai_agent'] + checks
  end

  # Los canales que nombró, si habla de conversaciones; nil si no.
  def support_conversation_kinds(args)
    kinds = support_channel_kinds(args)
    kinds if kinds.any? || INBOX_TOPIC.match?(support_problem_text(args).downcase)
  end

  # La de nombre más largo que aparezca en lo que escribió («mi campaña «Promo» no envía»).
  def support_campaign_named_in(args)
    text = support_problem_text(args).downcase
    TrackingCampaign.where(account_id: @account.id).pluck(:name).compact
                    .select { |name| name.length >= 3 && text.include?(name.downcase) }.max_by(&:length)
  end

  def support_receivable_named_in(args)
    text = support_problem_text(args).downcase
    @account.receivable_customers.pluck(:name).select { |name| support_names?(text, name) }.max_by(&:length)
  end

  def support_automation_named_in(args)
    text = support_problem_text(args).downcase
    @account.automation_rules.pluck(:name).compact.select { |name| name.length >= 3 && text.include?(name.downcase) }.max_by(&:length)
  end

  # Sin bandeja, o solo el canal: «whatsapp» como bandeja es el canal, no la primera que lo traiga en el nombre (decía «tienes una» habiendo 10).
  # Si la nombró entre comillas («Whatsapp»), sí es esa bandeja: así llegan los botones «Revisa a fondo «…»».
  def support_only_channel?(value)
    return true if value.blank?
    return false if turn.to_h[:question].to_s.downcase.include?("«#{value.downcase}»")

    SUPPORT_CHANNEL_WORDS.keys.any? { |word| value.downcase.match?(/\A(?:#{word.source})\z/) }
  end

  def support_channel_kinds(args)
    text = [support_problem_text(args), args['inbox']].join(' ').downcase
    SUPPORT_CHANNEL_WORDS.select { |word, _kind| text.match?(/(?<![[:alpha:]])#{word.source}(?![[:alpha:]])/) }.values
  end

  def support_channel_inbox(args) = support_inbox(args) || support_single_inbox(args)

  # Dijo «mi whatsapp» o «mi gmail» y solo tiene uno: es ese, y se revisa a fondo. El vistazo de todas no trae la causa
  # (docs/dali_terceros_y_correo_plan.md §9, segunda medición).
  def support_single_inbox(args)
    kinds = support_channel_kinds(args)
    return unless kinds.one?

    found = support_own_inboxes.includes(:channel).select { |inbox| Support::Checks::Channels.type_name(inbox).start_with?(kinds.first) }
    found.first.id if found.one?
  end

  def support_own_inboxes
    @grant.admin? ? @account.inboxes : @account.inboxes.where(id: InboxMember.where(user_id: @user.id).select(:inbox_id))
  end

  # El filtro guardado que nombró, solo si habla de filtros o carpetas («mi filtro Urgentes sale vacío»).
  def support_view_named_in(args)
    text = support_problem_text(args).downcase
    return unless text.match?(/filtro|carpeta|vista/)

    CustomFilter.visible_for(@user, account: @account).pluck(:name).select { |name| support_names?(text, name) }.max_by(&:length)
  end

  # «No veo la bandeja X»: X es justo la que no está entre las suyas, así que se busca en toda la empresa, pero solo por
  # su nombre completo, el que la persona escribió: nunca se le enseñan ni se le sugieren las que no ve.
  def support_permission_inbox(args)
    named = @account.inboxes.find_by('LOWER(name) = ?', args['inbox'].to_s.strip.downcase) if args['inbox'].present?
    named ||= support_inbox_named_in(args)
    named ? named.id : support_inbox(args)
  end

  def support_inbox_named_in(args)
    text = support_problem_text(args).downcase
    return unless text.match?(INBOX_TOPIC)

    @account.inboxes.select(:id, :name).select { |inbox| support_names?(text, inbox.name) }.max_by { |inbox| inbox.name.length }
  end

  def support_names?(text, name)
    name.to_s.length >= 3 && text.match?(/(?<![[:alnum:]])#{Regexp.escape(name.downcase)}(?![[:alnum:]])/)
  end

  # Primero las bandejas del canal que nombró; si nombró uno y hay de ese, solo esas.
  def support_suggestions(reports, args = {})
    findings = reports.grep(Support::Report).flat_map(&:problems).select { |finding| finding.code.end_with?('.overview') }
    support_of_named_channel(findings, args).filter_map { |finding| finding.title[/«([^»]+)»/, 1] }.uniq
                                            .first(SUPPORT_MAX_SUGGESTIONS).map { |name| "Revisa a fondo «#{name}»" }
  end

  # A la IA solo le llegan las bandejas del canal que nombró: gpt-4o-mini contaba todas aunque la regla diga que no.
  # La revisión guardada (SupportSession) conserva todo.
  def support_only_named_channel(report, args)
    return report unless report.is_a?(Support::Report) && report.check == 'channel'

    findings = support_of_named_channel(report.findings, args)
    findings = [support_none_of_channel(args)] if findings.empty? && report.findings.any?
    Support::Report.new(check: report.check, target: report.target, findings: findings)
  end

  def support_brief(report)
    return report unless report.is_a?(Support::Report)

    data = report.to_h
    findings = data['findings']
    listed = report.findings.all? { |item| item.code.end_with?('.overview') }
    return data.merge('total' => findings.size, 'findings' => findings.first(SUPPORT_MAX_LISTED)) if listed

    data.merge('findings' => findings.first(Assistant::SupportTools::SUPPORT_MAX_FINDINGS))
  end

  # Solo filtra el vistazo de bandejas (una línea por bandeja, «Ventas» (WhatsApp por Twilio)). Si no hay ninguna de ese
  # canal no vuelven las demás: preguntaban por WhatsApp y ofrecía «Revisa a fondo» las de correo (23/12/2026).
  def support_of_named_channel(findings, args)
    kinds = support_channel_kinds(args)
    listed, others = findings.partition { |finding| finding.code.match?(/\Achannel\..+\.overview\z/) }
    return findings if kinds.empty? || listed.empty?

    others + listed.select { |finding| kinds.any? { |kind| finding.title.match?(/» \(#{Regexp.escape(kind)}[^()]*\)\z/) } }
  end

  def support_none_of_channel(args)
    Support::Finding.new(code: 'channel.none_of_kind', status: 'ok',
                         title: "No tiene bandejas de #{support_channel_kinds(args).to_sentence(locale: :es)} a la vista")
  end
end

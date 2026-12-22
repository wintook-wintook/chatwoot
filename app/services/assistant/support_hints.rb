# frozen_string_literal: true

# Asistente (Dali) — agente de soporte · F11 (docs/agente_soporte_plan.md): lo que se deduce de lo que escribió, para
# no depender de que la IA mande cada dato. Salió de la prueba real en dev:
#   - los correos del sistema solo cuando el problema va de eso (si no, tapaban la causa real);
#   - la campaña que nombró aunque la IA no la mande;
#   - los botones «Revisa a fondo» del canal que nombró (WhatsApp → sus bandejas de WhatsApp).
# Se incluye en Assistant::SupportTools.
module Assistant::SupportHints
  SUPPORT_MAX_SUGGESTIONS = 3
  SYSTEM_MAIL_TOPIC = /aviso|invitaci|contraseñ|notificaci|olvid|correos? del sistema/i
  # Canal → cómo sale en el título del hallazgo (config/support/channels.yml, names).
  SUPPORT_CHANNEL_WORDS = {
    /whats ?app/ => 'WhatsApp', /correos?|e?-?mail|buz[oó]n/ => 'Correo', /telegram/ => 'Telegram',
    /facebook|messenger/ => 'Facebook', /instagram/ => 'Instagram', /tik ?tok/ => 'TikTok', /sms/ => 'SMS', /line/ => 'LINE'
  }.freeze

  private

  def support_problem_text(args) = [args['problem'], turn.to_h[:question]].compact.join(' ')

  def support_mail_topic?(args) = SYSTEM_MAIL_TOPIC.match?(support_problem_text(args))

  # La de nombre más largo que aparezca en lo que escribió («mi campaña «Promo» no envía»).
  def support_campaign_named_in(args)
    text = support_problem_text(args).downcase
    TrackingCampaign.where(account_id: @account.id).pluck(:name).compact
                    .select { |name| name.length >= 3 && text.include?(name.downcase) }.max_by(&:length)
  end

  def support_automation_named_in(args)
    text = support_problem_text(args).downcase
    @account.automation_rules.pluck(:name).compact.select { |name| name.length >= 3 && text.include?(name.downcase) }.max_by(&:length)
  end

  def support_channel_kinds(args)
    text = support_problem_text(args).downcase
    SUPPORT_CHANNEL_WORDS.select { |word, _kind| text.match?(/(?<![[:alpha:]])#{word.source}(?![[:alpha:]])/) }.values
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

    Support::Report.new(check: report.check, target: report.target, findings: support_of_named_channel(report.findings, args))
  end

  def support_of_named_channel(findings, args)
    kinds = support_channel_kinds(args)
    findings.select { |finding| kinds.any? { |kind| finding.title.include?("(#{kind})") } }.presence || findings
  end
end

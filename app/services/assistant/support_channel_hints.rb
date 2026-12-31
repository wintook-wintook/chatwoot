# frozen_string_literal: true

# Asistente (Dali) — agente de soporte: de cuál canal o bandeja habla, por lo que escribió. Se incluye en Assistant::SupportHints.
module Assistant::SupportChannelHints
  # Preguntas que no son de que el canal falle: conectarlo, o qué puede ver o hacer alguien.
  NOT_CHANNEL = %w[email_setup permission visibility access].freeze
  # Canal → cómo sale en el título del hallazgo (config/support/channels.yml, names).
  SUPPORT_CHANNEL_WORDS = {
    /whats ?app/ => 'WhatsApp', /correos?|e?-?mail|gmail|outlook|hotmail|buz[oó]n/ => 'Correo', /telegram/ => 'Telegram',
    /facebook|messenger/ => 'Facebook', /instagram/ => 'Instagram', /tik ?tok/ => 'TikTok', /sms/ => 'SMS', /line/ => 'LINE'
  }.freeze

  private

  # Las revisiones que pidió, más la del canal si hace falta.
  def support_run_all(checks, args)
    reports = checks.map { |check| support_run(check, args) }
    support_channel_too?(checks, reports, args) ? reports << support_run('channel', args) : reports
  end

  # «Mis plantillas ya no salen por WhatsApp»: la IA revisó las reglas de campañas y la causa (Meta restringió la cuenta) está en el canal. Pida la
  # revisión que pida, si no encontró nada y se sabe de cuál bandeja habla, también se revisa (docs/dali_terceros_y_correo_plan.md §9).
  def support_channel_too?(checks, reports, args)
    return false if checks.include?('channel') || checks.intersect?(NOT_CHANNEL) || args['conversation'].present?

    reports.grep(Support::Report).none? { |report| report.problems.any? } && support_channel_inbox(args).present?
  rescue ArgumentError, ActiveRecord::RecordNotFound # la bandeja que mandó no es de las suyas: ya lo dice la otra revisión
    false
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
end

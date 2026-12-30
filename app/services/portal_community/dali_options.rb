# Los botones de pedir_aclaracion llevan nombres que existen. El modelo ofreció «Canal 1 | Canal 2» sin haber consultado nada; la persona
# eligió uno y luego se le dijo que no existía (30/12/2026). Se incluye en DaliAnswer, junto con DaliToolRunner.
#   ¿cuál canal?    → los de su cuenta (PortalCommunity::ChannelDiagnosis#which); si solo hay uno, no se pregunta
#   lo demás        → primero que consulte; si insiste, la pregunta va sin esos botones
module PortalCommunity::DaliOptions
  THINGS = 'canal|bandeja|agente(?: ia)?|campaña|equipo|etiqueta|usuario|conversaci[oó]n|automatizaci[oó]n|regla|plantilla|opci[oó]n'.freeze
  MADE_UP = /\A(?:#{THINGS})\s+(?:#\s?)?(?:\d{1,2}|[a-z])\z/i
  WHICH_CHANNEL = /\bcu[aá]l(?:es)?\b.{0,30}\b(?:canal|bandeja)/i
  # «¿Cuál canal quieres conectar?» habla de tipos de canal, no de los que tiene.
  NEW_CHANNEL = /\b(?:conect|agreg|crea|nuev|a[ñn]ad)/i
  NOT_A_NAME = /\A(?:otr[oa]s?|tod[oa]s?|ningun[oa]|no (?:lo )?s[eé]|no estoy segur[oa])\b/i

  private

  def clarify(question, options)
    options = options.map { |option| option.to_s.squish }.compact_blank.uniq.first(PortalCommunity::DaliToolRunner::MAX_OPTIONS)
    return ask_with(question, options) if question.blank? || @member.nil?
    return ask_which_channel(question) if invented_channels?(question, options)

    invented = made_up(options)
    return ask_with(question, options - invented) if invented.empty? || @warned_options

    @warned_options = true
    { error: "#{invented.join(', ')}: no hay nada con ese nombre en su cuenta. Consulta mi_cuenta y pregunta con los nombres que traiga." }
  end

  def made_up(options) = options.select { |option| option.match?(MADE_UP) && real_names.exclude?(option.downcase) }
  def invented_channels?(question, options) = channel_question?(question) && options.any? { |option| unknown_channel?(option) }
  def channel_question?(question) = question.match?(WHICH_CHANNEL) && !question.match?(NEW_CHANNEL)
  def unknown_channel?(option) = !option.match?(NOT_A_NAME) && !channels.any_like?(option)
  def channels = @channels ||= PortalCommunity::ChannelDiagnosis.new(**account_scope)

  def ask_which_channel(question)
    step = channels.which(question)
    return ask_with(step[:ask], step[:choices]) if step[:ask]
    return step if step[:error]

    { error: "Solo tiene uno así: «#{step[:inbox].name}». No preguntes cuál: contesta de ese con mi_cuenta (bandeja), o con " \
             'diagnosticar_canal si no funciona.' }
  end

  def real_names
    @real_names ||= begin
      account = @member.account
      [account.inboxes.pluck(:name), account.teams.pluck(:name), account.labels.pluck(:title), account.campaigns.pluck(:title),
       TrackingTemplate.where(account_id: account.id).pluck(:name), account.users.pluck(:name)].flatten.compact.to_set { |name| name.squish.downcase }
    end
  end
end

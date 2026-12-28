# Centro de ayuda · Comunidad (F5, D2/D6): la respuesta del chat con IA de un portal.
#
# Contesta SOLO con los artículos del portal (PortalCommunity::ArticleSearch) y las soluciones aprobadas de su
# comunidad, dichas como no oficiales. Si ningún artículo coincide no se llama a OpenAI: se dice que no se encontró
# y se ofrece hablar con una persona.
# Llave (D6): portal de Dali → la de Kontrolya (si el servidor no la tiene, la integración OpenAI de la cuenta dueña del
# portal, que es la de Kontrolya); portal de cliente → la de la integración OpenAI de su cuenta (nunca la cortesía de
# Kontrolya: sin integración el chat ni siquiera se puede prender).
class PortalCommunity::ChatAnswer < Cases::Ai::BaseService
  # failed: no hubo respuesta por una falla (sin llave, OpenAI caído); no es un hueco de los artículos (F6).
  Result = Struct.new(:content, :article_ids, :answered, :failed, keyword_init: true)

  CONTEXT_CHARS = 16_000
  HISTORY_TURNS = 3
  MAX_TOKENS = 700
  # Solo un saludo, sin pregunta: se saluda sin buscar artículos ni llamar a OpenAI.
  GREETING = /\A[\s¿?¡!.,]*(?:(?:hola+|holi|buen(?:os|as)?|d[ií]as?|tardes|noches|qu[eé]\s+tal|saludos|
              hello|hi|hey|good\s+(?:morning|afternoon|evening))[\s¿?¡!.,]*)+\z/xi
  ARTICLE_NUMBER = /(art[ií]culo|article)\s+[\[#]?(\d+)\]?/i

  def initialize(portal:)
    super(account: portal.account)
    @portal = portal
  end

  # history: [PortalChatMessage] anteriores de la plática (las últimas se usan como contexto).
  # article: el que el visitante tiene abierto; cuenta primero.
  # rejected: [PortalChatMessage] respuestas a esta misma pregunta que recibieron 👎. Se vuelve a buscar sin los
  # artículos que ya citaron; si no queda ninguno distinto, se dice que no hay otra respuesta.
  def answer(question, history: [], article: nil, rejected: [])
    @rejected = rejected
    return greeting if question.to_s.match?(GREETING)

    hits = search(question, article)
    return nothing_found if hits.empty?

    @open_article_id = article&.id if hits.first.article.id == article&.id

    data = chat(system: system_prompt, user: user_prompt(question, hits, history), json: true, max_tokens: MAX_TOKENS)
    return unavailable unless data.is_a?(Hash) && data['answer'].present?

    result_from(data, hits)
  end

  protected

  def model = AiModels::AGENTS

  def api_key
    return @api_key if defined?(@api_key)

    # Dali: la de Kontrolya; si el servidor no la tiene (develop), la de la cuenta dueña del portal, que es la de Kontrolya.
    @api_key = (Kontrolya::AiTrial.platform_key.presence if @portal.dali_portal?) || own_key
  end

  def own_key = @portal.account.hooks.find_by(app_id: 'openai', status: 'enabled')&.settings&.dig('api_key').presence

  private

  # Sin los artículos que ya citaron las respuestas con 👎.
  def search(question, article)
    used = @rejected.flat_map(&:article_ids).map(&:to_i)
    PortalCommunity::ArticleSearch.new(@portal).search(question, prefer: article, exclude: used)
  end

  def result_from(data, hits)
    cited = Array(data['article_ids']).map(&:to_i) & hits.map { |hit| hit.article.id }
    answered = data['answered'] != false
    content = without_numbers(data['answer'].to_s.strip, hits)
    main = hits.find { |hit| hit.article.id == cited.first }&.article if answered
    Result.new(content: with_article_link(content, main), article_ids: cited, answered: answered)
  end

  # «El artículo 463»: ese número es interno; se dice su título.
  def without_numbers(content, hits)
    titles = hits.to_h { |hit| [hit.article.id, hit.article.title] }
    content.gsub(ARTICLE_NUMBER) do
      titles[Regexp.last_match(2).to_i] ? "#{Regexp.last_match(1)} «#{titles[Regexp.last_match(2).to_i]}»" : Regexp.last_match(0)
    end
  end

  # Cierra la respuesta con la liga al artículo de donde salió (el primero citado), si el modelo no la puso ya.
  def with_article_link(content, article)
    return content unless article

    url = "/hc/#{@portal.slug}/articles/#{article.slug}"
    return content if content.include?(url)

    "#{content}\n\n#{I18n.t('portal_community.chat.read_more', link: "[#{article.title}](#{url})")}"
  end

  def greeting = Result.new(content: I18n.t('portal_community.chat.greeting', agent: @portal.chat_agent_name), article_ids: [], answered: true)

  def nothing_found = @rejected.any? ? no_other : not_found

  def not_found = Result.new(content: I18n.t('portal_community.chat.not_found'), article_ids: [], answered: false)

  def no_other = Result.new(content: I18n.t('portal_community.chat.no_other'), article_ids: [], answered: false)

  def unavailable
    Result.new(content: I18n.t('portal_community.chat.unavailable'), article_ids: [], answered: false, failed: true)
  end

  def system_prompt
    <<~PROMPT
      Te llamas «#{@portal.chat_agent_name}» y eres el asistente del Centro de ayuda «#{@portal.name}». Contestas dudas SOLO con los ARTÍCULOS que vienen en el mensaje.
      Reglas:
      - Usa únicamente lo que dicen los ARTÍCULOS. No inventes pantallas, botones, pasos, precios ni datos.
      - Si los artículos no contestan la pregunta, dilo con honestidad, no adivines y pon "answered": false.
      - Las «Soluciones de usuarios» NO son oficiales: úsalas solo si el artículo no lo resuelve y dilo como «otros usuarios comentan que…».
      - Respuesta clara y bien acomodada, en Markdown sencillo:
        · una frase inicial que conteste directo;
        · si son pasos, lista numerada (1., 2., 3.), un paso por renglón;
        · nombres de menús, pantallas y botones en **negritas** (ej. **Ajustes › Bandejas de entrada**);
        · párrafos cortos separados por un renglón en blanco; máximo unos 12 renglones en total;
        · sin HTML, sin tablas y sin títulos con #.
      - Si el visitante pregunta por «esto», «aquí» o «este artículo», se refiere al ARTÍCULO ABIERTO (si viene marcado).
      - Si vienen RESPUESTAS QUE NO LE SIRVIERON, el visitante ya las vio y dijo que no le sirvieron: no las repitas ni
        las resumas; contesta desde otro artículo u otro ángulo. Si los artículos no traen nada distinto, dilo y pon "answered": false.
      - El número entre corchetes de cada artículo es interno: va solo en "article_ids"; en tu respuesta di su título.
      - Nunca pidas contraseñas, tarjetas ni otros datos personales.
      - Contesta en el idioma de la pregunta. #{ContactTrackings::CustomerTone::RULE}
      Devuelve SOLO JSON: {"answer": "tu respuesta", "article_ids": [ids de los artículos que usaste], "answered": true o false}
    PROMPT
  end

  def user_prompt(question, hits, history)
    per_article = CONTEXT_CHARS / hits.size
    articles = hits.map { |hit| article_block(hit, per_article) }.join("\n\n")
    previous = history.last(HISTORY_TURNS * 2).map { |m| "#{m.role == 'user' ? 'Visitante' : 'Asistente'}: #{m.content}" }
    parts = ["ARTÍCULOS:\n#{articles}"]
    parts << "PLÁTICA PREVIA:\n#{previous.join("\n")}" if previous.any?
    parts << "RESPUESTAS QUE NO LE SIRVIERON:\n#{@rejected.map { |m| "- #{m.content}" }.join("\n")}" if @rejected.any?
    parts << "PREGUNTA:\n#{question}"
    parts.join("\n\n")
  end

  def article_block(hit, chars)
    opened = hit.article.id == @open_article_id ? ' (ARTÍCULO ABIERTO: el que el visitante está leyendo)' : ''
    text = "### [#{hit.article.id}] #{hit.article.title}#{opened}\n#{hit.article.content.to_s.truncate(chars)}"
    return text if hit.solutions.empty?

    "#{text}\nSoluciones de usuarios (no oficiales):\n#{hit.solutions.map { |s| "- #{s[:author]}: #{s[:text]}" }.join("\n")}"
  end
end

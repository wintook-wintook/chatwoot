# frozen_string_literal: true

# ================================================================================
# proyecto@contact_tracking - BASE DE CONOCIMIENTO
# ================================================================================
# Cuatro modos según la directiva en complementary_prompt:
#
#   @buscar_predefinidas          → pgvector sobre knowledge_items (Respuestas predefinidas)
#   @buscar_articulo              → pgvector sobre knowledge_items (artículos del Centro de Ayuda)
#   @buscar_foro(nombre_fuente)   → Discourse AI semantic search via KnowledgeSource
#   @discourse                    → Discourse AI semantic search via integración del inbox
#
# RETORNO: true si se envió respuesta, false si no hay resultados o error.
# ================================================================================

class KnowledgeBaseResponseService
  # Configuración para modo pgvector (canned responses)
  DEFAULTS = {
    'similarity_threshold' => 0.20,
    'max_results' => 3,
    # proyecto@predefinidas_que_contestan: 3 items x MAX_ITEM_CHARS.
    'max_context_chars' => 10_500
  }.freeze

  # Configuración para modo Discourse
  MAX_RESULTS    = 3
  MAX_HISTORY    = 6
  # Por item recuperado. proyecto@predefinidas_que_contestan: es lo mismo que se deja guardar
  # en una respuesta predefinida (CannedResponse::MAX_AGENT_CHARS): lo que se guarda, el
  # agente lo recibe completo. Antes 2000; las que ya pasan siguen con SectionFit.
  MAX_ITEM_CHARS = 3500
  # Umbral para @buscar_predefinidas(GRUPO). El general (0.20) es deliberadamente
  # permisivo: sobre el corpus completo, traer algo flojo es mejor que no traer nada.
  # En un grupo pasa lo contrario. Un grupo es un corpus estrecho y hecho a proposito
  # -- las instrucciones de gestion, por ejemplo -- y ahi lo mas cercano SIEMPRE existe:
  # con una sola instruccion cargada, "necesito actualizar mis datos fiscales" recuperaba
  # el contrato de la cotizacion y el agente pedia licencias, correo y razon social para
  # una gestion que no tiene nada que ver. Medido sobre ese corpus: la gestion correcta da
  # similitud 0.650 y las ajenas 0.333, 0.287 y 0.081, asi que 0.45 las separa con margen.
  # Aqui no encontrar nada es un resultado util: significa "no hay instruccion para esto".
  GROUP_SIMILARITY_THRESHOLD = 0.45
  MAX_POST_CHARS = 2000

  # Class method (además de la instancia, abajo) para que KnowledgeBase::Context lo
  # reutilice sin necesitar una instancia de este servicio (no hay @message/@tracking
  # en un request headless de /knowledge_base/directive).
  def self.kbase_setting(account, key)
    overrides = account.custom_attributes&.dig('kbase_search') || {}
    value     = overrides[key.to_s]
    value.present? ? value.to_f : DEFAULTS[key.to_s]
  end

  # El corpus de @buscar_predefinidas(GRUPO) y su umbral (ver #grouped_items): de clase
  # para que «Probar fuentes» busque igual que el motor (crear_agente_conversando §15).
  def self.grouped_items(account, source_type, group)
    scope = account.knowledge_items.where(source_type: source_type)
    return scope if group.blank?

    negated = group.start_with?('!')
    name    = group.delete_prefix('!').strip
    return scope if name.blank?

    # proyecto@predefinidas_que_contestan: «General», «Ficha» u «Objeción» es la categoría
    # fija; cualquier otro grupo, el principio del nombre. Misma regla en
    # KnowledgeBase::CannedGroup (amarradas por canned_group_spec).
    if source_type == 'canned_response' && (kind = KnowledgeBase::CannedGroup.kind_named(name))
      Rails.logger.info "[KBase] \u{1F5C2}\uFE0F Tipo #{negated ? 'excluido' : 'exigido'}: #{kind}"
      return KnowledgeBase::CannedGroup.by_kind(scope, kind, negated)
    end

    pattern = "#{ActiveRecord::Base.sanitize_sql_like(name)}%"
    Rails.logger.info "[KBase] \u{1F5C2}\uFE0F Grupo #{negated ? 'excluido' : 'exigido'}: #{name}"

    # title IS NULL en la rama negada: un NOT ILIKE contra NULL da NULL y descartaria el
    # item en silencio.
    negated ? scope.where('title IS NULL OR title NOT ILIKE ?', pattern) : scope.where('title ILIKE ?', pattern)
  end

  # Solo el grupo positivo sube el liston. El negado (!GESTION) sigue siendo el corpus
  # general con un recorte, no un corpus estrecho, asi que conserva el umbral de siempre.
  def self.group_threshold(group)
    return nil if group.blank? || group.start_with?('!')

    GROUP_SIMILARITY_THRESHOLD
  end

  # `branch:` — rama ya decidida por el job (@ruta). Se recibe para no clasificar dos
  # veces y pagar dos llamadas al LLM en el mismo turno. `:auto` = clasificar aquí.
  # welcome: la bienvenida apartada del turno (WelcomeMessage::Held); va al inicio de la respuesta.
  def initialize(message, tracking: nil, branch: :auto, welcome: nil)
    @welcome      = welcome
    @branch       = branch
    @route        = nil
    @message      = message
    @tracking     = tracking
    @account      = message.account
    @inbox        = message.inbox
    @conversation = message.conversation
  end

  def perform
    return true if next_lookup_page

    directive = detect_directive
    unless directive
      Rails.logger.info '[KBase] ⏭️  Sin directiva kbase → skip'
      return false
    end
    return false if @message.content.blank?

    question = @message.content.strip
    follow_named_topic(question)
    @search_texts = search_queries(question)
    Rails.logger.info "[KBase] 🔍 Modo: #{directive[:mode]}#{" (#{directive[:source_name]})" if directive[:source_name]}"
    ContactTrackings::EngineTrace.source(directive) # proyecto@diagrama_agente_ia F0

    case directive[:mode]
    when :erp_query
      perform_erp_query(question)
    when :canned_response
      perform_pgvector(question, 'canned_response', directive[:group])
    when :article
      perform_pgvector(question, 'article')
    when :knowledge_source
      perform_discourse(question, directive[:source_name])
    when :google_doc
      perform_google_doc(question, directive[:source_name])
    when :google_sheet
      perform_google_sheet(question, directive[:source_name])
    when :discourse_integration
      perform_discourse_integration(question)
    when :contpaq_support
      perform_contpaq(question, directive[:source_name])
    when :sheet_lookup
      perform_sheet_lookup(question, directive[:source_name])
    else
      false
    end
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1')
    Rails.logger.error "[KBase] ❌ Error: #{e.message}"
    Rails.logger.error e.backtrace.first(3).join("\n")
    false
  end

  private

  # Un turno corto suele continuar el tema anterior sin nombrarlo, y buscar solo con él
  # trae documentación de otro asunto: "y para 20?" devolvía SALUDOS DE CORTESIA en vez
  # de la tabla de precios, y "no manda error solo no llega" hilos de entrega de correo
  # en vez del hilo de pedidos que se venía tratando.
  #
  # No se intenta adivinar cuál de las dos consultas es la buena: se buscan LAS DOS —la
  # pregunta tal cual y la pregunta con el tema heredado— y se entrelazan los resultados.
  # Antes era una sola consulta elegida por heurística, y la heurística fallaba en ambos
  # sentidos: enriquecer "trabajan los domingos?" le metía ruido, y no enriquecer "no
  # manda error solo no llega" le quitaba el sujeto. Buscando las dos, ninguno de los dos
  # errores puede ocurrir; el precio es una recuperación extra en los turnos cortos.
  CONTINUATION_RE    = /\A\s*(?:¿\s*)?(?:y|e|o|pero|entonces|tambi[eé]n)\b/i
  ANAPHORA_RE        = /\b(?:eso|esa|ese|esos|esas|aquello|lo mismo)\b/i
  MAX_FOLLOWUP_WORDS = 8

  # ¿Vale la pena la segunda recuperación? En los turnos cortos y en los que arrancan con
  # conector o llevan un demostrativo sin antecedente.
  def worth_inheriting_topic?(question)
    words = question.to_s.split.size
    return false if words.zero?
    return true if words <= MAX_FOLLOWUP_WORDS

    question.match?(CONTINUATION_RE) || question.match?(ANAPHORA_RE)
  end

  # La pregunta tal cual y, cuando aplica, la misma con el tema de la conversación (las
  # variables de texto libre, ver topic_query) y con el de los mensajes anteriores del
  # cliente. La pregunta original nunca se toca: esto solo alimenta la búsqueda.
  def search_queries(question)
    [question, topic_query(question), inherited_query(question)].compact.uniq
  end

  # 11/11/2026 (cuenta 1128, pilas 261109): «¿En qué enlace me inscribo?» no nombra la
  # carrera, así que la ficha de la carrera no entraba entre los 3 resultados y el modelo
  # inventó la liga; «formas y precio de titulación» trajo una maestría y puso su precio.
  # La carrera ya estaba guardada en CARRERA. Una variable declarada como texto libre
  # («CARRERA = VACÍO | valor») es el tema de la conversación: con valor, se busca también
  # «valor + pregunta». Se salta si la pregunta ya lo nombra o el valor es uno declarado
  # (VACÍO). Genérico: no sabe que se llama CARRERA.
  def topic_query(question)
    return nil if @tracking.nil? || @conversation.nil?

    definition = ContactTrackings::ConversationVariables.definition_for(@tracking)
    return nil if definition.blank?

    temas = topic_values(definition, question)
    return nil if temas.empty?

    Rails.logger.info "[KBase] 🎯 Búsqueda con el tema guardado: #{temas.join(', ').truncate(80)}"
    "#{temas.join(' ')} #{question}".truncate(500)
  end

  def topic_values(definition, question)
    pregunta = ContactTrackings::ConversationVariables.key(question)
    ContactTrackings::ConversationVariables.current(@tracking, @conversation, definition).filter_map do |nombre, valor|
      var = definition.variable(nombre)
      next unless var&.dig(:free) && valor.present?
      next if var[:options].any? { |o| ContactTrackings::ConversationVariables.key(o) == ContactTrackings::ConversationVariables.key(valor) }
      next if pregunta.include?(ContactTrackings::ConversationVariables.key(valor))

      valor
    end
  end

  def inherited_query(question)
    return nil unless worth_inheriting_topic?(question)
    return nil if @conversation.blank?

    # reorder, no order: la asociación messages ya trae su propio ORDER BY y un
    # order() encadenado se suma detrás en vez de reemplazarlo — devolvía siempre
    # los dos mensajes más viejos de la conversación en vez de los dos anteriores.
    previous = @conversation.messages.incoming
                            .where('id < ?', @message.id)
                            .reorder(id: :desc).limit(2)
                            .pluck(:content).compact_blank
    return nil if previous.empty?

    enriched = "#{previous.reverse.join(' ')} #{question}".truncate(500)
    Rails.logger.info "[KBase] 🧵 Turno corto → segunda búsqueda con contexto: #{enriched.truncate(120)}"
    enriched
  end

  # Qué entra dentro del tope. Antes se entrelazaban las listas (1.º de cada consulta, luego
  # 2.º…) para que todas quedaran representadas. 18/11/2026 (cuenta 1, conv 182): con la
  # ficha de la carrera dividida en «Datos generales y costos» y «Plan de estudios… y
  # titulación», «que precio tiene» trajo Apartar precio (0.425, de la pregunta sola), la
  # parte de titulación (0.742) y Mensualidad (0.356): la parte de costos (0.721, 2.º lugar
  # de las consultas con el tema) quedó fuera y el modelo inventó precio y beca.
  #
  # Ahora cada consulta tiene un lugar asegurado —su mejor resultado— solo si compite: a no
  # más de REPRESENTATION_MARGIN del mejor del turno. El resto de los lugares se llena por
  # parecido, venga de la consulta que venga. Se conserva lo que el entrelazado cuidaba (la
  # pregunta sola gana cuando el tema heredado mete ruido, porque entonces su mejor resultado
  # es alto) sin que un 0.425 le quite el lugar a un 0.721.
  REPRESENTATION_MARGIN = 0.15

  # Para los foros (Discourse), que no traen similitud: alternar sigue siendo la forma de
  # que cada consulta quede representada.
  def interleave(lists)
    return [] if lists.empty?

    Array.new(lists.map(&:size).max.to_i) { |i| lists.pluck(i) }.flatten.compact
  end

  def pick_items(lists, max)
    best = ->(item) { item.respond_to?(:neighbor_distance) && item.neighbor_distance ? 1 - item.neighbor_distance : 0.0 }
    todos = lists.flatten
    return [] if todos.empty?

    tope = todos.map(&best).max
    asegurados = lists.filter_map(&:first).select { |item| best.call(item) >= tope - REPRESENTATION_MARGIN }.uniq(&:id)
    resto = todos.sort_by { |item| -best.call(item) }.uniq(&:id).reject { |item| asegurados.any? { |a| a.id == item.id } }
    (asegurados + resto).first(max)
  end

  # Recupera con TODAS las consultas del turno sobre el mismo scope y elige (pick_items).
  # nil = ninguna consulta pudo embeberse (fallo de API); [] = se buscó y no hubo nada.
  def search_items(scope, threshold: nil)
    threshold ||= kbase_setting('similarity_threshold')
    lists = Array(@search_texts).filter_map do |query|
      embedding = generate_embedding_openai(query)
      next if embedding.blank?

      scope.search_by_embedding(embedding, limit: kbase_setting('max_results'), threshold: threshold).to_a
    end
    return nil if lists.empty?

    items = by_similarity(pick_items(lists, kbase_setting('max_results').to_i), lists)
    ContactTrackings::EngineTrace.fragments(items) # proyecto@diagrama_agente_ia F0
    items
  end

  # pick_items decide QUÉ entra; el orden en que se
  # le entregan al modelo es otro asunto: de la más parecida a la menos, con la mejor
  # similitud que tuvo cada item en cualquiera de las consultas. 11/11/2026 (cuenta 1128,
  # conv 205): CARRERA=Trabajo Social y «No me alcanza… ¿tiene un precio mejor?». La
  # pregunta sola trajo Derecho (0.48) y la de «CARRERA + pregunta», Trabajo Social (0.67);
  # entrelazadas, Derecho quedó como [FUENTE 1], el modelo dio la beca de Derecho y cambió
  # la carrera de la conversación.
  def by_similarity(items, lists)
    best = {}
    lists.flatten.each do |item|
      next unless item.respond_to?(:neighbor_distance) && item.neighbor_distance

      best[item.id] = item if best[item.id].nil? || item.neighbor_distance < best[item.id].neighbor_distance
    end
    items.each_with_index.sort_by { |item, i| [best[item.id]&.neighbor_distance || 1.0, i] }.map { |item, _| best[item.id] || item }
  end

  # ==============================================================================
  # Detección de directiva
  # ==============================================================================

  # @ruta — si el agente declara rutas por rama, la fuente la elige la rama del turno y
  # no la precedencia del catálogo. Sin rutas declaradas, el comportamiento de siempre.
  def detect_directive
    cp = @tracking&.complementary_prompt.to_s
    route_map = ContactTrackings::RouteMap.parse(cp)
    return directive_for_branch(route_map) if route_map.present?

    KnowledgeBase::Directives.detect(cp)
  end

  # Clasifica el turno en una de las ramas declaradas y devuelve SOLO la directiva de
  # esa rama. Una rama sin fuente (guion) devuelve nil: el turno sigue al conversacional.
  def directive_for_branch(route_map)
    route = if @branch == :auto
              ContactTrackings::BranchClassifierService.new(
                @tracking, @message, route_map, recent_context: recent_context_for_branch
              ).classify
            else
              @branch
            end
    # Se guarda aunque la rama no tenga fuente: branch_scope_rule la necesita para
    # decirle al modelo qué se decidió (ver agent_system_prompt).
    @route = route
    return nil if route.nil? || !route.source?

    directive = KnowledgeBase::Directives.detect(route.directive)
    Rails.logger.info "[KBase] 🧭 Rama '#{route.name}' → #{directive.inspect}"
    directive
  end

  def recent_context_for_branch
    return '' if @conversation.blank?

    @conversation.messages.where(message_type: %i[incoming outgoing])
                 .where('id < ?', @message.id).order(id: :desc).limit(4)
                 .select { |m| ContactTrackings::ContextLine.recent?(m, @message) }
                 .reverse.map { |m| "#{m.incoming? ? 'Cliente' : 'Asesor'}: #{ContactTrackings::ContextLine.brief(m.content)}" }
                 .join("\n")
  rescue StandardError
    ''
  end

  # Las fuentes Google (Doc/Sheet) reutilizan la conexión de Google Calendar:
  # si la cuenta no tiene esa feature, las directivas {{doc:}}/{{hoja:}} no operan.
  def google_feature_enabled?
    @account.feature_enabled?('google_calendar')
  end

  # ==============================================================================
  # MODO {{consulta:}} — interpolación determinista de datos del ERP (Bot Cobrador).
  # Reemplaza cada {{consulta:...}} de la plantilla por el resultado de la consulta
  # predefinida y envía el texto ya interpolado. Sin IA, fail-soft, scoped a la cuenta.
  # ==============================================================================
  #
  # proyecto@erp_productos (docs/erp_productos_plan.md §3): si la directiva pide parámetros
  # a la IA ("?"), va por perform_erp_asked; sin "?", el camino de siempre.
  def perform_erp_query(question)
    template = erp_source
    return perform_erp_asked(question, template) if ExternalDb::ConsultaDirectiveRenderer.asks?(template)

    rendered = ExternalDb::ConsultaDirectiveRenderer.new(
      account: @account, contact: @conversation&.contact, inbox: @inbox
    ).render(template).strip

    if rendered.blank?
      Rails.logger.info '[KBase] ⚠️ {{consulta:}} no produjo texto → sin respuesta'
      return false
    end

    send_reply(rendered)
    true
  end

  # §3.6: con rutas, la {{consulta:}} es la FUENTE de la ruta del turno, y es lo único que
  # se usa. Antes se renderizaba el Entrenamiento entero: el cliente recibía el prompt
  # completo con sus @ruta. Sin rutas, el Entrenamiento, como siempre.
  def erp_source
    route_directive = @route&.directive.to_s
    return route_directive if ExternalDb::ConsultaDirectiveRenderer.contains?(route_directive)

    @tracking&.complementary_prompt.to_s
  end

  # La IA llena los "?", corre la consulta y el agente redacta con esos datos exactos.
  # Si no aplica (el mensaje no la pide, falló), false: el motor contesta como siempre.
  def perform_erp_asked(question, source)
    data = ExternalDb::AskedConsulta.new(source: source, question: question, conversation: @conversation,
                                         history: load_history).call
    return false unless data

    reply = generate_contextual_reply(question, nil, erp_data: data)
    return false if reply.blank?

    send_reply(with_branch_tag(reply))
    true
  end

  # ==============================================================================
  # MODO CONTPAQi — Agente de Servicio (API remota)
  # ==============================================================================
  # A diferencia de las demas fuentes, esta NO devuelve contexto para que lo redacte
  # OpenAI: devuelve la respuesta ya escrita y las fuentes que la respaldan. Pasarla por
  # el modelo seria pedirle que reescriba una respuesta ya fiel a la documentacion del
  # fabricante, justo lo contrario de la regla de fidelidad del resto del motor.
  #
  # Por lo mismo NO se guarda kb_history: la memoria del hilo la lleva CONTPAQi, y se
  # activa con solo mandarle el conversation_id.
  #
  # Consecuencia asumida: el complementary_prompt del agente (tono, regla de evidencia,
  # no diagnosticar) no aplica aqui, porque quien redacta es CONTPAQi.
  def perform_contpaq(question, source_name)
    source = @account.knowledge_sources.active
                     .find_by(['source_type = ? AND LOWER(name) = LOWER(?)', 'contpaq_support', source_name.to_s])
    if source.blank?
      Rails.logger.info "[KBase] ⚠️ Fuente CONTPAQi '#{source_name}' no encontrada → sin respuesta"
      return false
    end

    user_id = Contpaq::UserIdBuilder.new(@conversation&.contact, @account).build
    if user_id.blank?
      Rails.logger.info '[KBase] ⚠️ Sin con que identificar al contacto → no se consulta a CONTPAQi'
      return false
    end

    result = Contpaq::ServiceAgent.new(source).answer(
      question: question, user_id: user_id, conversation_id: contpaq_conversation_id, images: contpaq_images
    )
    return false unless result.ok?

    deliver_contpaq(result, source)
    true
  end

  # Los tres casos que contestan 200 sin ser respuesta (falta especificar el producto,
  # pregunta fuera de alcance, saludo) se entregan igual. El plan daba por hecho que
  # llegaban con `sources` vacio y que por eso no llevarian footer; medido contra el
  # servicio real, eso SOLO se cumple en un hilo nuevo. Con historial, CONTPAQi
  # responde "¿de que producto hablas?" y adjunta las 5 fuentes del turno anterior.
  # Ver contpaq_footer.
  def deliver_contpaq(result, source)
    answer = with_branch_tag(result.answer)
    footer = contpaq_footer(result.sources)
    Rails.logger.info "[KBase] 🇲🇽 CONTPAQi respondio (#{result.sources.size} fuente(s), msg #{result.message_id})"

    reply = send_reply(footer.present? ? "#{answer}#{footer}" : answer)
    Contpaq::FeedbackService.remember(reply, source: source, message_id: result.message_id)
  end

  # `source_url` viene como cadena vacia —nunca null— cuando el documento no tiene URL
  # publica: esa fuente no debe producir un enlace roto, asi que se descarta del footer.
  #
  # El texto dice "Documentacion relacionada" y no "Mas informacion" a proposito. Las
  # fuentes son las del HILO, no necesariamente las de esta respuesta: medido contra el
  # servicio real, un "¿de que producto de CONTPAQi hablas?" en un hilo con historial
  # llega con las 5 fuentes del turno anterior. "Mas informacion" prometia la respuesta
  # a lo que se acababa de preguntar y llevaba a otro tema; "documentacion relacionada"
  # es cierto en los dos casos.
  def contpaq_footer(sources)
    url = Array(sources).find { |s| s[:url].present? }&.dig(:url)
    return '' if url.blank?

    "\n\n📚 Documentación relacionada: #{url}"
  end

  # Su presencia es lo que activa la memoria del lado de CONTPAQi. Se usa display_id y no
  # id: es el numero que ve el agente, y es lo que hay que citar al reportar un problema.
  # El saneado contra el charset permitido lo hace ServiceAgent.
  def contpaq_conversation_id
    return nil if @conversation.blank?

    "acct-#{@account.id}-conv-#{@conversation.display_id}"
  end

  # Capturas del mensaje del cliente: CONTPAQi las acepta como URL http(s).
  def contpaq_images
    urls = @message.attachments.to_a.filter_map do |attachment|
      attachment.file_url if attachment.file_type == 'image'
    end
    urls.presence
  rescue StandardError
    nil
  end

  # ==============================================================================
  # MODO 1 — pgvector local (Respuestas predefinidas / artículos del Centro de Ayuda)
  # ==============================================================================

  # Reparte el corpus de respuestas predefinidas entre ramas: @buscar_predefinidas(GESTION)
  # trae solo las que se llaman asi, y (!GESTION) todas las demas. Se filtra en SQL, antes
  # de la busqueda vectorial, asi que no cuesta una consulta extra: entra como WHERE en la
  # misma query.
  #
  # El grupo es un PREFIJO del nombre de la respuesta predefinida (su short_code, que es
  # lo que se vectoriza como titulo). Se eligio una convencion de nombre y no una columna
  # nueva para no pedir migracion ni cambios de pantalla: renombrar la respuesta basta.
  #
  # De clase (crear_agente_conversando §15): la pestaña «Probar fuentes» busca con el
  # mismo alcance y el mismo umbral que el motor, sin copiarlos.
  def grouped_items(source_type, group)
    self.class.grouped_items(@account, source_type, group)
  end

  def group_threshold(group)
    self.class.group_threshold(group)
  end

  def perform_pgvector(question, source_type, group = nil)
    scope = grouped_items(source_type, group)
    items = only_item_of_group(scope, group)
    # proyecto@predefinidas_que_contestan: buscar y escoger (nil = apagada o falló la IA →
    # la búsqueda de siempre).
    items ||= select_items(scope, question) if selecting?(source_type)
    items ||= search_items(scope, threshold: group_threshold(group))
    return false if items.nil?

    # proyecto@predefinidas_prompt — un guion en curso sigue aunque este mensaje no
    # encuentre nada: "el martes a las 10" no se parece a ninguna respuesta predefinida.
    prompt = canned_prompt_for(source_type, items)
    if items.empty? && prompt.nil? && !selection_none?
      Rails.logger.info "[KBase] ⚠️ Sin resultados en #{source_type}"
      return false
    end

    Rails.logger.info "[KBase] ✅ #{items.size} resultado(s) en #{source_type}"

    reply_text = (canned_prompt_reply(question, prompt) if prompt)
    reply_text ||= generate_contextual_reply(question, pgvector_context(items, question)) if items.any?
    # La IA no escogió ninguna: el agente lo dice (o contesta con lo que su Entrenamiento da
    # por cierto) en vez de que el turno pase al conversacional sin saber que no había dato.
    reply_text ||= generate_contextual_reply(question, selection_none_context) if selection_none?
    return false if reply_text.blank?

    source_tag = @account.knowledge_sources.find_by(source_type: source_type)&.name ||
                 I18n.t("knowledge_sources.names.#{source_type}", locale: @account.locale.presence || I18n.default_locale)
    send_reply("#{with_branch_tag(reply_text)}\n\n_#{source_tag}_")
    true
  end

  # 25/11/2026: con @buscar_predefinidas(GRUPO) la rama ya eligió el tema. Si el grupo deja UNA
  # sola predefinida, es esa: el umbral de similitud (GROUP_SIMILARITY_THRESHOLD) dejaba fuera
  # frases normales («si me gustó», «¿dónde están?») y la rama contestaba con otra cosa o con
  # nada. Con dos o más, la búsqueda de siempre. Sin grupo o con grupo negado, nada cambia.
  def only_item_of_group(scope, group)
    return nil if group.blank? || group.start_with?('!')

    unica = scope.limit(2).to_a
    return nil unless unica.one?

    Rails.logger.info "[KBase] 🗂️ Grupo #{group}: una sola predefinida → «#{unica.first.title}» sin umbral"
    unica
  end

  def pgvector_context(items, question)
    context = items_context(items, question).truncate(kbase_setting('max_context_chars'))
    @selection ? "#{KnowledgeBase::Selection::RULES}\n\n#{context}" : context
  end

  # ==============================================================================
  # proyecto@predefinidas_que_contestan — BUSCAR Y ESCOGER (ver KnowledgeBase::Selection)
  # ==============================================================================

  # Solo respuestas predefinidas, y solo en las cuentas que la tienen prendida.
  def selecting?(source_type)
    source_type == 'canned_response' && KnowledgeBase::Selection.enabled?(@account, @conversation)
  end

  # Las escogidas, en el orden en que la IA las puso (la principal primero: es la que manda
  # si trae prompt, ver canned_prompt_for). nil si la IA no contestó.
  def select_items(scope, question)
    subjects = topic_subjects
    candidates = KnowledgeBase::Candidates.new(scope, queries: @search_texts, question: question, subjects: subjects,
                                                      embed: method(:generate_embedding_openai)).call
    selector = KnowledgeBase::Selector.new(@account, api_key: openai_api_key)
    result = selector.call(question: question, candidates: candidates, conversation: recent_context_for_branch,
                           subjects: subjects)
    if result.nil?
      Rails.logger.warn '[KBase] ⚠️ La selección falló → búsqueda de siempre'
      return nil
    end

    @selection = result.merge(subjects: subjects, candidates: candidates)
    trace_selection(selector.last_usage)
    result[:chosen].map(&:item)
  end

  def selection_none?
    @selection.present? && @selection[:none]
  end

  # Lo que recibe el modelo cuando no se escogió ninguna: qué falta y lo más cercano que sí
  # existe (solo si se parece de verdad), para ofrecerlo.
  NEARBY_SIMILARITY = 0.45

  def selection_none_context
    cercanas = @selection[:candidates].select { |c| c.similarity.to_f >= NEARBY_SIMILARITY }
                                      .sort_by { |c| -c.similarity.to_f }.map { |c| c.item.title.to_s }
    KnowledgeBase::Selection.none_context(@selection[:missing], cercanas)
  end

  # Los valores de las variables de texto libre (el sujeto en curso: PRODUCTO, SUCURSAL,
  # CARRERA…). Como topic_values, pero también los que la pregunta ya nombra: aquí sirven
  # para reconocer las fichas de ese sujeto, no para enriquecer la búsqueda.
  def topic_subjects
    return [] if @tracking.nil? || @conversation.nil?

    definition = ContactTrackings::ConversationVariables.definition_for(@tracking)
    return [] if definition.blank?

    ContactTrackings::ConversationVariables.current(@tracking, @conversation, definition).filter_map do |nombre, valor|
      var = definition.variable(nombre)
      next unless var&.dig(:free) && valor.present?
      next if var[:options].any? { |o| ContactTrackings::ConversationVariables.key(o) == ContactTrackings::ConversationVariables.key(valor) }

      valor
    end
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1', level: 'warning')
    Rails.logger.warn "[KBase] ⚠️ Sujeto en curso: #{e.message}"
    []
  end

  # Para el probador (AgentTester::Trace): cuántas candidatas, cuáles se escogieron y por qué.
  def trace_selection(usage)
    chosen = @selection[:chosen]
    ContactTrackings::EngineTrace.record('fragmentos', chosen.map do |c|
      { 'titulo' => c.item.title.to_s.truncate(120), 'similitud' => c.similarity }.compact
    end)
    ContactTrackings::EngineTrace.record('seleccion', {
      'candidatas' => @selection[:candidates].size,
      # Para el entrenador del probador: ¿la que debía llegar estaba entre las candidatas?
      'candidatas_titulos' => @selection[:candidates].map { |c| c.item.title.to_s.truncate(120) },
      'sujeto' => @selection[:subjects].presence,
      'escogidas' => chosen.map do |c|
        { 'titulo' => c.item.title.to_s.truncate(120), 'tipo' => KnowledgeBase::Selection.item_kind(c.item),
          'por' => c.via, 'por_que' => @selection[:reasons][c.item.id] }.compact
      end,
      'ninguna' => @selection[:none],
      'falta' => @selection[:missing].presence,
      'tokens' => usage&.values_at('prompt_tokens', 'completion_tokens')&.compact&.sum
    }.compact)
    Rails.logger.info "[KBase] 🎯 Selección: #{chosen.size} de #{@selection[:candidates].size} candidatas" \
                      "#{" (ninguna: #{@selection[:missing]})" if @selection[:none]}"
  end

  # Ver KnowledgeBase::DataGuard. Una vez se le pide la respuesta sin los datos que no vio;
  # si siguen, se quitan las oraciones que los traen.
  DATA_RETRY = 'REVISIÓN: tu respuesta trae estos datos que NO aparecen en la información que tienes ni en tus ' \
               'instrucciones: %<values>s. Reescribe la respuesta completa sin ellos. Si el cliente los necesita, ' \
               'dilo como piden tus instrucciones para cuando no tienes el dato. Solo la respuesta, sin explicar.'

  def guard_data(reply, messages)
    seen = messages.pluck(:content).join("\n")
    invented = KnowledgeBase::DataGuard.invented(reply, seen)
    return reply if invented.empty?

    Rails.logger.warn "[KBase] 🔢 Datos que no están en las fuentes: #{invented.join(', ')} → se pide de nuevo"
    retry_messages = messages + [{ role: 'assistant', content: reply },
                                 { role: 'user', content: format(DATA_RETRY, values: invented.join(', ')) }]
    second = call_openai_simple(retry_messages, max_tokens: 800)&.strip
    second = guard_links(strip_echoed_sources(second), messages) if second.present?
    final = second.presence || reply
    still = KnowledgeBase::DataGuard.invented(final, seen)
    final = KnowledgeBase::DataGuard.strip(final, still) if still.any?
    ContactTrackings::EngineTrace.record('datos_quitados', { 'inventados' => invented.first(5), 'quedaron' => still.first(5) })
    final.presence
  end

  # SectionFit y no truncate: un item largo conserva las secciones que tienen que ver con
  # la pregunta en vez de solo sus primeros MAX_ITEM_CHARS (ver KnowledgeBase::SectionFit).
  # Solo la pregunta del turno, NO las búsquedas heredadas: 11/11/2026 (Santos 10) «no hay
  # otras ofertas más bajas» heredó «relaciones internacionales» de un mensaje anterior, el
  # perfil de egreso le ganó a «Costos y becas» y el modelo inventó una segunda beca.
  def items_context(items, question)
    items.map.with_index(1) do |i, n|
      contenido = staged_offers(i.content, i.title)
      # proyecto@predefinidas_que_contestan: con la selección, cada una con su marca.
      marca = @selection ? "[#{KnowledgeBase::Selection.label(i, @selection[:subjects])}] " : ''
      "#{n}. #{marca}#{i.title}\n#{KnowledgeBase::SectionFit.call(contenido, question, MAX_ITEM_CHARS, title: i.title)}"
    end.join("\n\n")
  end

  # Ver KnowledgeBase::StagedOffers: con SIGUIENTE_OFERTA=PRIMERA_BECA el modelo no ve la
  # segunda beca (cuenta 613 conv 87: «¿y no hay otra beca más?» la daba aunque no tocaba).
  def staged_offers(content, title)
    definition = @tracking && ContactTrackings::ConversationVariables.definition_for(@tracking)
    return content if definition.blank?

    values = ContactTrackings::ConversationVariables.current(@tracking, @conversation, definition)
    filtrado = KnowledgeBase::StagedOffers.filter(content, definition, values)
    Rails.logger.info "[KBase] 🎚️ Ofertas que aún no tocan, ocultas en '#{title}'" unless filtrado.equal?(content)
    filtrado
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1', level: 'warning')
    Rails.logger.warn "[KBase] ⚠️ No se pudieron escalonar las ofertas: #{e.message}"
    content
  end

  # proyecto@predefinidas_prompt — la respuesta predefinida con prompt que manda en este
  # mensaje (ver KnowledgeBase::CannedPrompt):
  #   1. la PRIMERA encontrada, si trae prompt (el mensaje es el prompt, o tiene Prompt de
  #      Contenido) — empieza su guion, o lo reemplaza si había otro;
  #   2. si no, el guion en curso de la conversación, si sigue valiendo;
  #   3. si no, ninguna (y se olvida el guion vencido, si había).
  def canned_prompt_for(source_type, items)
    return nil unless source_type == 'canned_response'

    prompt = KnowledgeBase::CannedPrompt.detect(@account, items) ||
             KnowledgeBase::CannedPrompt.resume(@account, @conversation, items)
    KnowledgeBase::CannedPrompt.forget!(@conversation) unless prompt
    prompt
  end

  # El agente redacta siguiendo el prompt, solo con esa respuesta (y, a mitad de un guion,
  # con lo que encontró la búsqueda por si el cliente preguntó otra cosa).
  # nil = la respuesta copió las instrucciones: se responde como siempre y el guion no
  # avanza.
  def canned_prompt_reply(question, prompt)
    Rails.logger.info "[KBase] 📝 Respuesta predefinida con prompt (#{prompt.mode}" \
                      "#{", guion en curso, mensaje #{prompt.turns + 1}" if prompt.continuing?}): #{prompt.canned.short_code}"
    reply = generate_contextual_reply(question, nil, canned_prompt: prompt)
    return nil if reply.blank?

    if prompt.closes?(reply)
      Rails.logger.info "[KBase] 🏁 Guion de '#{prompt.canned.short_code}' cerrado con su etiqueta"
      KnowledgeBase::CannedPrompt.forget!(@conversation)
    else
      prompt.remember!(@conversation, @route&.name)
    end
    reply
  end

  # ==============================================================================
  # MODO Google Doc — pgvector local scoped a UNA fuente (por nombre único)
  # Directiva {{doc:nombre}}. A diferencia de @buscar_predefinidas/@buscar_articulo
  # (que filtran por source_type), aquí se filtra por knowledge_source_id porque
  # puede haber varios Google Docs y el nombre direcciona a uno concreto.
  # ==============================================================================

  def perform_google_doc(question, source_name)
    return false unless google_feature_enabled?

    source = @account.knowledge_sources.active
                     .where(source_type: 'google_doc')
                     .where('LOWER(name) = LOWER(?)', source_name)
                     .first
    unless source
      Rails.logger.warn "[KBase] ⚠️ Google Doc '#{source_name}' no encontrado o inactivo"
      return false
    end

    items = search_items(@account.knowledge_items.where(knowledge_source_id: source.id))
    return false if items.nil?

    if items.empty?
      Rails.logger.info "[KBase] ⚠️ Sin resultados en Google Doc '#{source.name}'"
      return false
    end

    context = pgvector_context(items, question)

    reply_text = generate_contextual_reply(question, context)
    return false if reply_text.blank?

    send_reply("#{with_branch_tag(reply_text)}\n\n_#{source.name}_")
    true
  end

  # ==============================================================================
  # MODO Google Sheet — directiva {{hoja:nombre}}
  #   modo FAQ  → pgvector scoped a la fuente (igual que Google Doc).
  #   modo Datos→ SheetQueryService: LLM traduce la pregunta y Ruby calcula exacto.
  # ==============================================================================

  def perform_google_sheet(question, source_name)
    return false unless google_feature_enabled?

    source = @account.knowledge_sources.active
                     .where(source_type: 'google_sheet')
                     .where('LOWER(name) = LOWER(?)', source_name)
                     .first
    unless source
      Rails.logger.warn "[KBase] ⚠️ Google Sheet '#{source_name}' no encontrado o inactivo"
      return false
    end

    return perform_sheet_faq(question, source) unless source.config['sheet_mode'] == 'data'

    perform_sheet_data(question, source)
  end

  def perform_sheet_data(question, source)
    result = SheetQueryService.new(source, question, @account).perform
    if result.blank?
      Rails.logger.info "[KBase] ⚠️ Sin resultado en hoja de datos '#{source.name}'"
      return false
    end

    # El número/resultado lo calcula Ruby (exacto); el LLM solo lo redacta natural.
    reply_text = generate_contextual_reply(question, "Resultado exacto a comunicar: #{result}")
    reply_text = result if reply_text.blank?
    send_reply("#{with_branch_tag(reply_text)}\n\n_#{source.name}_")
    true
  end

  def perform_sheet_faq(question, source)
    return true if count_in_sheet(question, source)

    items = search_items(@account.knowledge_items.where(knowledge_source_id: source.id))
    return false if items.nil?

    if items.empty?
      Rails.logger.info "[KBase] ⚠️ Sin resultados en hoja FAQ '#{source.name}'"
      return false
    end

    hidden = sheet_lookup_columns(source)
    # SheetRowFit y no truncate: cortar al final se comía las últimas columnas de las filas largas.
    filas = items.map.with_index(1) do |i, n|
      "#{n}. #{i.title}\n#{KnowledgeBase::SheetRowFit.call(without_columns(i.content, hidden), MAX_ITEM_CHARS)}"
    end
    context = filas.join("\n\n").truncate(kbase_setting('max_context_chars'))
    reply_text = generate_contextual_reply(question, context)
    return false if reply_text.blank?

    send_reply("#{with_branch_tag(reply_text)}\n\n_#{source.name}_")
    true
  end

  # [OPCIONES] conteos (03/12/2026, conv. 72 de SSUSA): «¿cuántas unidades tienes?» no se parece a
  # ninguna fila, la búsqueda no traía nada y el modelo contestaba el saludo. Con la opción, una
  # pregunta de cuántos se cuenta en la hoja (como el modo Datos); si no se puede, sigue como siempre.
  COUNT_RE = /\bcu[aá]nt[oa]s\b|\btotal\b/i

  def count_in_sheet(question, source)
    return false unless question.match?(COUNT_RE) && ContactTrackings::AgentOptions.on?(@tracking, 'conteos')

    result = SheetQueryService.new(source, question, @account).perform
    return false if result.blank?

    # Es lo que hay en la hoja, no lo que está libre hoy (conv. 72: «24 unidades disponibles»).
    contexto = "Resultado exacto a comunicar: #{result} (contado en la hoja; no dice cuántas están libres hoy, no digas «disponibles»)"
    reply_text = generate_contextual_reply(question, contexto).presence || result
    send_reply("#{with_branch_tag(reply_text)}\n\n_#{source.name}_")
    true
  end

  # ==============================================================================
  # proyecto@hoja_buscar — {{hoja_buscar:}} como FUENTE de la ruta (pieza 2, 26/09/2026)
  #   @ruta(asignacion: …): {{hoja_buscar: Unidades | economico=? | operador, placas, color}}
  # Ruby busca las filas exactas; el modelo solo redacta con ellas. Para los datos que el
  # cliente pide tal cual (operador, placas, teléfono), la búsqueda por parecido de
  # {{hoja:}} traía la fila equivocada o ninguna.
  # ==============================================================================
  # El estilo con Entrenamiento propio: el suyo (ver #reply_style_rule).
  AGENT_STYLE_RULE = 'Responde solo lo que preguntó, con esa información. Respeta la longitud, el tono y la pregunta ' \
                     'final que piden tus instrucciones. No agregues cierres genéricos ("¿Hay algo más en lo que ' \
                     'le podamos ayudar?", "estamos aquí para ayudarle", "quedamos atentos").'
  MAX_LOOKUP_ROWS = ContactTrackings::SheetLookup::Pages::SIZE
  NO_MATCH_RULE = 'Dilo con claridad y no inventes otra opción ni la tomes de mensajes anteriores.'

  def perform_sheet_lookup(question, inner)
    return false unless google_feature_enabled?

    spec = ContactTrackings::SheetLookup.parse(inner)
    return false if spec.nil?

    answer_sheet_lookup(question, inner, spec, run_sheet_lookup(spec))
  end

  def run_sheet_lookup(spec)
    ContactTrackings::SheetLookup.new(@account, spec, conversation: @conversation, variables: lookup_variables,
                                                      synonyms: ContactTrackings::SheetSynonyms.parse(@tracking&.complementary_prompt)).call
  end

  # offset: cuántas filas ya se le dieron (ver SheetLookup::Pages).
  def answer_sheet_lookup(question, inner, spec, result, offset: 0)
    context = sheet_lookup_context(spec, result, offset)
    return false if context.nil?

    reply_text = generate_contextual_reply(question, context)
    return false if reply_text.blank?

    reply = send_reply("#{with_branch_tag(reply_text)}\n\n_#{spec.sheet}_")
    remember_lookup_page(reply, inner, result, offset)
    follow_switch(result.switch, reply_text)
    true
  end

  # «¿Cuáles son las otras?» después de una búsqueda cortada: la misma búsqueda, la página
  # siguiente, sin importar a qué rama lo mande el clasificador. Si al correrla otra vez
  # cambian los criterios (nombró otra cosa), es una búsqueda nueva y sigue el camino normal.
  def next_lookup_page
    page = ContactTrackings::SheetLookup::Pages.pending(@tracking, @conversation, @message)
    return false if page.nil? || !google_feature_enabled?

    spec = ContactTrackings::SheetLookup.parse(page['directive'])
    result = spec && run_sheet_lookup(spec)
    return false unless result&.ok? && result.criteria == page['criteria'] && result.rows.size > page['shown']

    @route = ContactTrackings::RouteMap.parse(@tracking.complementary_prompt).routes.find { |r| r.name == page['route'] }
    Rails.logger.info "[KBase] 📄 Ver más de '#{page['route']}': desde la fila #{page['shown'] + 1} de #{result.rows.size}"
    ContactTrackings::EngineTrace.record('ver_mas', { 'ruta' => page['route'], 'desde' => page['shown'] + 1, 'total' => result.rows.size })
    answer_sheet_lookup(@message.content.strip, page['directive'], spec, result, offset: page['shown'])
  end

  def remember_lookup_page(reply, inner, result, offset)
    return unless result.ok?

    total = result.rows.size
    ContactTrackings::SheetLookup::Pages.save(@tracking, @conversation, reply,
                                              { 'route' => @route&.name, 'directive' => inner, 'criteria' => result.criteria,
                                                'shown' => [offset + MAX_LOOKUP_ROWS, total].min, 'total' => total })
  end

  # El cliente cambió de valor (otra carrera) y la respuesta ya habla del nuevo, pero el
  # modelo no lo escribió en su línea VARIABLES: se guarda aquí. Ver SheetLookup::Switch.
  def follow_switch(switch, reply_text)
    return if switch.nil? || @tracking.nil?

    definition = ContactTrackings::ConversationVariables.definition_for(@tracking)
    variable = definition&.variable(switch.variable)
    return if variable.nil?
    return unless switch.confirmed_by?(ContactTrackings::ConversationVariables.strip(@tracking, reply_text))

    actual = ContactTrackings::ConversationVariables.current(@tracking, @conversation, definition)[switch.variable].to_s
    return if switch.from.none? { |valor| ContactTrackings::SheetNumbers.names?(actual, valor) }

    value = definition.coerce(variable[:name], switch.to)
    return if value.nil?

    resets = ContactTrackings::ConversationVariables::SwitchResets.for(@tracking, variable[:name])
    ContactTrackings::ConversationVariables.apply!(@tracking, @conversation, resets.merge(variable[:name] => value))
  end

  # Las VARIABLES del agente en esta conversación, para que un «carrera=?» use CARRERA.
  def lookup_variables
    return {} if @tracking.nil? || @conversation.nil?

    ContactTrackings::ConversationVariables.current(@tracking, @conversation)
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1', level: 'warning')
    Rails.logger.warn "[KBase] ⚠️ Variables para {{hoja_buscar:}}: #{e.message}"
    {}
  end

  # La página siguiente: que no repita las que ya dio ni diga «algunas opciones».
  def page_note(offset, total)
    return '' if offset.zero?

    hasta = [offset + MAX_LOOKUP_ROWS, total].min
    ". Son las #{offset + 1} a #{hasta} de #{total}: las primeras #{offset} ya se las diste, no las repitas"
  end

  # Lo que quedó fuera: el cliente puede pedirlas (SheetLookup::Pages).
  def more_note(restantes)
    return '' unless restantes.positive?

    "\n(y #{restantes} más: dile que hay #{restantes} más y pregúntale si quiere verlas)"
  end

  # Con «orden:», el modelo sabe que la primera fila es la más barata (o la mayor) de la hoja.
  def order_note(spec)
    order = spec.order
    return '' if order.nil?

    sentido = order.direction == 'menor' ? 'de menor a mayor' : 'de mayor a menor'
    ", de toda la hoja y ordenados por #{order.column} #{sentido}"
  end

  # nil = la hoja no respondió (no existe, columna mal escrita): sigue el conversacional.
  # 21/11/2026 (Seminuevos Valera): con 2 filas «entre 100 mil y 150 mil» el modelo contestó
  # «no contamos con unidades en ese precio»: no sabía que esas filas SON lo que pidió.
  def match_note(result, total)
    criterios = result.criteria.to_a.grep_v(/\Aorden:/)
    return '' if criterios.empty?

    "\nEstas #{total} fila(s) cumplen lo que pidió el cliente (#{criterios.join('; ')}): dáselas; no digas que no hay."
  end

  def sheet_lookup_context(spec, result, offset = 0)
    case result.status
    when :ok
      filas = ContactTrackings::SheetLookup.describe(spec, result.rows)
      "Datos exactos de la hoja «#{spec.sheet}» (úsalos tal cual; lo que no esté aquí no lo sabes)" \
        "#{order_note(spec)}#{page_note(offset, filas.size)}:\n#{filas.drop(offset).first(MAX_LOOKUP_ROWS).join("\n")}" \
        "#{more_note(filas.size - offset - MAX_LOOKUP_ROWS)}#{match_note(result, filas.size)}"
    when :needs_value
      "Para responder falta saber «#{result.asked}». Pregúntaselo al cliente en una sola pregunta; no respondas nada más."
    when :no_match
      "En la hoja «#{spec.sheet}» no hay ninguna fila con: #{result.criteria.join('; ')}. #{NO_MATCH_RULE}"
    else
      Rails.logger.warn "[KBase] ⚠️ {{hoja_buscar:}} sin respuesta: #{result.status} #{result.missing}"
      nil
    end
  end

  # proyecto@hoja_buscar — las columnas que una {{hoja_buscar:}} del Entrenamiento regresa
  # sobre esta hoja son para la agenda, no para el cliente. Medido el 25/09/2026: con
  # Calendar_ID en el contexto, «¿qué horarios tiene la TP-64?» le pasó al cliente los links
  # de los calendarios internos.
  def sheet_lookup_columns(source)
    ContactTrackings::SheetLookup.agenda_specs(@tracking&.complementary_prompt)
                                 .select { |spec| spec.sheet.casecmp?(source.name) }
                                 .flat_map(&:returns).map { |col| col.strip.downcase }.uniq
  end

  # Las filas FAQ se vectorizan como «columna: valor» por línea.
  def without_columns(content, columns)
    return content if columns.empty?

    content.to_s.lines.reject { |line| columns.include?(line.split(':', 2).first.to_s.strip.downcase) }.join.strip
  end

  def generate_contextual_reply(question, context, erp_data: nil, canned_prompt: nil)
    api_key = openai_api_key
    return nil unless api_key

    first_name = @message.sender&.name&.split&.first || 'cliente'
    header     = agent_system_prompt || <<~SYSTEM.strip
      Eres un asesor de #{@account.name}. Responde como un humano amable y conocedor.
      NUNCA menciones que eres un bot ni que consultaste una base de datos.
    SYSTEM
    objective     = @tracking&.objective.to_s
    system_prompt = [
      header,
      ("Objetivo de la conversación: #{objective}" if objective.present?),
      agent_context_block,
      ContactTrackings::AgentAttachments.hint(@tracking&.tracking_template),
      variables_rule,
      branch_scope_rule.presence,
      ContactTrackings::MediaNote.rule(ContactTrackings::MediaNote.with_marks(question, @message))
    ].compact_blank.join("\n\n")

    user_prompt = <<~USER.strip
      El cliente #{first_name} preguntó: "#{ContactTrackings::MediaNote.with_marks(question, @message).truncate(300)}"

      Información relevante:
      #{context}

      #{reply_style_rule}
      No uses prefijos como "Asesor:" ni comillas al inicio o final.
      #{customer_tone_rule}

      FIDELIDAD A LA FUENTE (regla dura): la información de arriba se recuperó por
      parecido semántico, así que puede tratar de un tema vecino pero distinto al que
      preguntó el cliente. Nunca la adaptes para que encaje: no sustituyas el sujeto de
      un procedimiento por el de la pregunta (si la fuente explica cómo cambiar el
      vendedor y preguntaron por el precio, NO escribas "para cambiar el precio" sobre
      los pasos del vendedor). Los nombres de permisos, parámetros, campos y menús se
      citan textualmente como aparecen en la fuente.

      #{agent_data_rule}#{missing_answer_rule}
    USER
    user_prompt = erp_user_prompt(first_name, question, erp_data) if erp_data
    user_prompt = canned_prompt_user_prompt(first_name, question, canned_prompt) if canned_prompt
    user_prompt = "#{user_prompt}\n\n#{variables_reminder}" if variables_reminder
    user_prompt = "#{conversation_turn_note}\n\n#{user_prompt}" if conversation_turn_note
    media_note = ContactTrackings::MediaNote.turn_note(ContactTrackings::MediaNote.with_marks(question, @message))
    user_prompt = "#{user_prompt}\n\n#{media_note}" if media_note

    history  = load_history
    messages = [{ role: 'system', content: system_prompt }]
    history.each do |h|
      messages << { role: 'user',      content: h['q'] }
      messages << { role: 'assistant', content: h['a'] }
    end
    messages << { role: 'user', content: user_prompt }

    reply = call_openai_simple(messages, max_tokens: 800)
            &.gsub(/\A[A-Za-záéíóúñÁÉÍÓÚÑ\s]{2,20}:\s*\n?/, '')
            &.strip
    return nil if reply.blank?

    reply = strip_echoed_sources(reply)
    reply = guard_links(reply, messages)
    reply = guard_data(reply, messages) if @selection && reply.present?
    return nil if reply.blank?

    # Se revisa ANTES de guardar el historial: una respuesta que copió las instrucciones
    # no puede quedar ahí, porque el modelo la vería en el turno siguiente.
    if canned_prompt&.leaks?(reply)
      Rails.logger.warn "[KBase] 🚫 La respuesta copió el prompt de '#{canned_prompt.canned.short_code}' → se descarta"
      return nil
    end

    save_history(history, question, reply)
    reply
  end

  # proyecto@erp_productos — el turno con los datos de una {{consulta:}} con "?".
  def erp_user_prompt(first_name, question, data)
    <<~USER.strip
      El cliente #{first_name} preguntó: "#{ContactTrackings::MediaNote.with_marks(question, @message).truncate(300)}"

      Datos exactos del sistema (#{data[:rows].size} resultado(s)):
      #{erp_rows_text(data)}

      Responde con esos datos. Tono natural y conversacional. No uses prefijos como "Asesor:" ni comillas.
      #{customer_tone_rule}

      DATOS EXACTOS (regla dura): precios, existencias, códigos y nombres se citan tal como
      están arriba. Nunca inventes productos, precios ni disponibilidad, ni completes con
      "parecidos" que no aparecen. Existencia 0 o negativa = sin existencia. Si no hay
      resultados, dilo y ofrece buscar de otra forma o pasarlo con un asesor. No
      menciones que consultaste un sistema ni los nombres de las columnas.
    USER
  end

  # "Si alguno SÍ es…": el catálogo escribe "Baseball" y el cliente "béisbol"; medido en F5,
  # el agente decía "no encontré bats" y en seguida ofrecía un bat.
  PARTIAL_NOTE = 'COINCIDENCIA PARCIAL: nada coincidió con todas las palabras del cliente; estos coinciden solo ' \
                 'con alguna. Si alguno SÍ es lo que pidió (otro idioma o sinónimo: baseball = béisbol), ' \
                 'preséntalo como lo que pidió; los demás, como opciones que podrían interesarle.'

  def erp_rows_text(data)
    return 'La consulta no encontró resultados.' if data[:rows].empty?

    lines = data[:rows].map.with_index(1) do |row, n|
      "#{n}. #{data[:columns].filter_map { |col| (v = erp_value(row[col])) && "#{col}: #{v}" }.join(' · ')}"
    end
    [(PARTIAL_NOTE if data[:partial]), *lines].compact.join("\n")
  end

  def erp_value(value)
    case value
    when nil, '' then nil
    when Float, BigDecimal then format('%.2f', value)
    when Time, DateTime, ActiveSupport::TimeWithZone, Date then value.strftime('%d/%m/%Y')
    else value.to_s
    end
  end

  # El turno en modo prompt: la pregunta y el bloque de la respuesta predefinida
  # (información + instrucciones). Las reglas del agente siguen en el system.
  def canned_prompt_user_prompt(first_name, question, canned_prompt)
    <<~USER.strip
      El cliente #{first_name} preguntó: "#{ContactTrackings::MediaNote.with_marks(question, @message).truncate(300)}"

      #{canned_prompt.turn_block}

      #{agent_system_prompt ? AGENT_STYLE_RULE : 'Tono natural y conversacional.'} No uses prefijos como "Asesor:" ni comillas al inicio o final.
      #{customer_tone_rule}
    USER
  end

  # Cómo cerrar la respuesta. Este texto va en el último mensaje, el que más pesa: con un
  # Entrenamiento propio, «completa y útil» le ganaba a sus reglas. Medido el 05/11/2026
  # (cuenta 1128, AGENTE ESCUELA v4.05 y v4.06, convs 119-121): el prompt prohibía con las
  # frases exactas «¿Hay algo más…?» y «estamos aquí para ayudarle», y salieron en casi
  # todas las respuestas; como el historial (kb_history) vuelve como ejemplo, se copiaban.
  def reply_style_rule
    return AGENT_STYLE_RULE if agent_system_prompt

    'Responde usando esa información de forma completa y útil. Tono natural y conversacional.'
  end

  # 11/11/2026 (cuenta 1128, conv 206-207, Agente Escuela v2): la regla de abajo («si la
  # fuente no cubre…, aclara que no tienes el procedimiento exacto») hace que «la fuente»
  # sea solo lo recuperado. Cuando la búsqueda no traía la predefinida, el modelo decía
  # «no tengo la información» de la dirección o del inicio de clases aunque su propio
  # Entrenamiento los tuviera («No tengo el procedimiento exacto para saber desde cuándo
  # puedes empezar»). Con Entrenamiento propio, lo que él y el Contexto dan por cierto
  # también es fuente.
  AGENT_DATA_RULE = 'Los datos que tus instrucciones y el contexto del negocio dan por ciertos también son fuente: ' \
                    'si contestan la pregunta, úsalos aunque la información de arriba no los traiga. '

  def agent_data_rule
    agent_system_prompt ? "#{AGENT_DATA_RULE}\n" : ''
  end

  # El Contexto del agente (tracking_template.ai_context: qué es el negocio, sus datos
  # generales) solo llegaba al conversacional; las respuestas de la base de conocimiento no
  # lo veían. Del template y no del tracking: el ai_context del tracking acumula notas de
  # estado (PAUSADO, ESPERANDO FECHA) que no son para el cliente.
  MAX_AGENT_CONTEXT_CHARS = 1500

  def agent_context_block
    context = @tracking&.tracking_template&.ai_context.to_s.strip
    return nil if context.blank?

    "Contexto del negocio:\n#{context.truncate(MAX_AGENT_CONTEXT_CHARS)}"
  end

  # Sin el dato: ver ContactTrackings::MissingAnswer (el motor no dicta la frase; manda a la
  # sección [SIN INFORMACIÓN] del Entrenamiento y solo prohíbe inventar).
  def missing_answer_rule
    ContactTrackings::MissingAnswer.rule(agent_system_prompt)
  end

  # ==============================================================================
  # MODO 2 — Discourse AI semantic search
  # ==============================================================================

  def perform_discourse(question, source_name)
    source = @account.knowledge_sources.active
                     .where('LOWER(name) = LOWER(?)', source_name)
                     .first
    unless source
      Rails.logger.warn "[KBase] ⚠️ KnowledgeSource '#{source_name}' no encontrado o inactivo"
      return false
    end

    result = search_discourse(@search_texts, source.config)
    if result[:context].blank?
      Rails.logger.info '[KBase] ⚠️ Sin resultados en Discourse → sin respuesta'
      return false
    end

    history = load_history
    answer  = ask_openai_with_history(question, result[:context], history)
    return false if answer.blank?

    answer         = strip_echoed_sources(answer, bare_links: true)
    answer, footer = split_declared_source(answer, result[:sources], question)
    return false if answer.blank?

    save_history(history, question, answer)
    answer = with_branch_tag(answer)
    send_reply(footer.present? ? "#{answer}#{footer}" : answer)
    true
  end

  # ==============================================================================
  # MODO 3 — Discourse integration (hook configurado por inbox)
  # ==============================================================================

  def perform_discourse_integration(question)
    hook = @account.hooks.find_by(app_id: 'discourse', inbox_id: @inbox.id, status: 'enabled')
    unless hook
      Rails.logger.warn '[KBase] ⚠️ @discourse: no hay integración Discourse activa para este inbox'
      return false
    end

    result = search_discourse(@search_texts, hook.settings)
    if result[:context].blank?
      Rails.logger.info '[KBase] ⚠️ @discourse: sin resultados → sin respuesta'
      return false
    end

    history = load_history
    answer  = ask_openai_with_history(question, result[:context], history)
    return false if answer.blank?

    answer         = strip_echoed_sources(answer, bare_links: true)
    answer, footer = split_declared_source(answer, result[:sources], question)
    return false if answer.blank?

    save_history(history, question, answer)
    answer = with_branch_tag(answer)
    send_reply(footer.present? ? "#{answer}#{footer}" : answer)
    true
  end

  # Llama al endpoint de Discourse AI semantic search y obtiene el contenido completo
  # Metadatos de los posts que devuelve UNA consulta, sin bajar el contenido: así los
  # resultados de varias consultas se fusionan primero y el fetch —con su rate limit de
  # 1.5s entre llamadas— se paga una sola vez, sobre la lista ya deduplicada y recortada.
  def discourse_hits(query, config)
    hits = KnowledgeBase::DiscourseSemanticSearch.hits(query, config)
    # Foro sin Discourse AI activo: la búsqueda normal (ver KnowledgeBase::DiscourseKeywordSearch).
    hits == KnowledgeBase::DiscourseSemanticSearch::NOT_AVAILABLE ? keyword_search(config).hits(query) : hits
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1')
    Rails.logger.error "[KBase] ❌ Error en Discourse search: #{e.message}"
    []
  end

  def keyword_search(config)
    @keyword_search ||= KnowledgeBase::DiscourseKeywordSearch.new(
      config, ask: ->(messages) { call_openai_simple(messages, max_tokens: 60, temperature: 0.0) }
    )
  end

  # Recibe TODAS las consultas del turno (ver search_queries) y devuelve un solo contexto
  # con los resultados de todas ellas, entrelazados y sin repetidos.
  def search_discourse(queries, config)
    url      = config['url'].to_s.chomp('/')
    api_key  = config['api_key'].to_s
    username = config['username'].presence || 'system'

    hits = interleave(Array(queries).map { |query| discourse_hits(query, config) })
           .uniq { |hit| hit[:post_id] }

    sources = []
    context = hits.first(MAX_RESULTS).each_with_index.filter_map do |hit, idx|
      sleep(1.5) if idx.positive? # evitar rate limit entre fetches consecutivos

      content = fetch_post_content(hit[:post_id], url, api_key, username).presence || hit[:blurb]
      next if content.blank?

      Rails.logger.info "[KBase]   📄 post##{hit[:post_id]} — #{hit[:title].truncate(50)} (#{content.length} chars)"

      # El índice se numera sobre `sources`, no sobre la posición del hit: los posts sin
      # contenido se descartan, así que las dos se desincronizan y el marcador [FUENTE n]
      # apuntaría al vecino.
      sources << { title: hit[:title], url: hit[:url], content: content }
      "[FUENTE #{sources.size}] #{hit[:title]}\n#{content}"
    end.join("\n\n")

    { context: context, sources: sources }
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1')
    Rails.logger.error "[KBase] ❌ Error armando contexto de Discourse: #{e.message}"
    { context: '', sources: [] }
  end

  # GET /posts/:id.json → campo `raw` (Markdown original)
  def fetch_post_content(post_id, url, api_key, username)
    return '' if post_id.blank?

    uri               = URI("#{url}/posts/#{post_id}.json")
    http              = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl      = uri.scheme == 'https'
    http.read_timeout = 8

    request = Net::HTTP::Get.new(uri)
    request['Api-Key']      = api_key if api_key.present?
    request['Api-Username'] = username
    request['Content-Type'] = 'application/json'

    response = http.request(request)
    unless response.is_a?(Net::HTTPSuccess)
      Rails.logger.warn "[KBase] ⚠️ post##{post_id} retornó HTTP #{response.code}"
      return ''
    end

    JSON.parse(response.body)['raw'].to_s.strip.truncate(MAX_POST_CHARS)
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1', level: 'warning')
    Rails.logger.warn "[KBase] ⚠️ No se pudo obtener post##{post_id}: #{e.message}"
    ''
  end

  # ==============================================================================
  # Historial de conversación (guardado en conversation.additional_attributes)
  # ==============================================================================

  def load_history
    @conversation.additional_attributes&.dig('kb_history') || []
  end

  # El {{nombre}} de un adjunto se guarda como «archivo enviado»: con el token tal cual,
  # el modelo lo imitaba en el turno siguiente y reenviaba el archivo.
  def save_history(history, question, answer)
    answer   = ContactTrackings::ConversationVariables.strip(@tracking, answer) if @tracking
    history << { 'q' => question, 'a' => ContactTrackings::AgentAttachments.for_history(answer) }
    history  = history.last(MAX_HISTORY)
    attrs    = (@conversation.additional_attributes || {}).merge('kb_history' => history)
    @conversation.update_columns(additional_attributes: attrs)
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1', level: 'warning')
    Rails.logger.warn "[KBase] ⚠️ No se pudo guardar historial: #{e.message}"
  end

  # ==============================================================================
  # OpenAI — con historial (para Discourse)
  # ==============================================================================

  def ask_openai_with_history(question, context, history)
    api_key = openai_api_key
    return nil unless api_key

    # temperature 0: con 0.5 el modelo ignoraba la regla de fidelidad en ~1 de cada 3
    # respuestas y volvía a servir el procedimiento de una fuente vecina como si fuera
    # el que le preguntaron. Aquí no queremos redacción creativa, queremos que se
    # ciña a la fuente.
    call_openai_simple(build_messages(question, context, history), max_tokens: 600, temperature: 0.0)
  end

  # El prompt del agente (complementary_prompt) es donde viven sus reglas: tono,
  # regla de evidencia, prohibición de diagnosticar, nombres exactos, etiquetas.
  # Antes solo lo recibía la rama de Discourse; la rama pgvector se quedaba con el
  # objetivo y respondía sin ninguna de esas reglas. Ahora ambas parten del mismo
  # texto, para que el agente se comporte igual sin importar de dónde salió la
  # información.
  def agent_system_prompt
    return nil if @tracking&.complementary_prompt.blank?

    # @ruta — las líneas de configuración se quitan ANTES que nada: en un agente
    # con rutas viven ahí las directivas de TODAS las ramas, y no deben llegar al
    # modelo (ni de rebote al cliente). Los tokens de directiva sueltos se quitan
    # también (ver KnowledgeBase::Directives.strip_tokens): son configuración, no
    # instrucciones para el modelo.
    # La sección [MENSAJE DE BIENVENIDA] la manda el motor tal cual en el primer mensaje
    # (ContactTrackings::WelcomeMessage): si el modelo la viera, la repetiría.
    prompt = ContactTrackings::WelcomeMessage.strip(ContactTrackings::RouteMap.strip(@tracking.complementary_prompt))
    KnowledgeBase::Directives.strip_tokens(prompt).presence
  end

  # El trato (tú o usted) que pide el prompt del agente, en el turno que más pesa. Ver
  # ContactTrackings::CustomerTone.rule_for: con la regla fija «de tú, salvo…» el agente de
  # usted tuteaba (cuenta 613, convs 85 y 87, 13/11/2026).
  def customer_tone_rule
    ContactTrackings::CustomerTone.rule_for(@tracking&.complementary_prompt)
  end

  # Ver ContactTrackings::ConversationVariables::TopicSwitch: si el cliente nombra otro
  # valor de una variable de texto libre (otra carrera), se cambia ANTES de buscar, para que
  # la búsqueda con el tema guardado (topic_query) y el modelo ya vean el nuevo.
  def follow_named_topic(question)
    return if @tracking.nil? || @conversation.nil?

    changes = ContactTrackings::ConversationVariables::TopicSwitch.changes_for(@tracking, @conversation, question, @account.id)
    return if changes.empty?

    resets = changes.keys.reduce({}) { |acc, nombre| acc.merge(ContactTrackings::ConversationVariables::SwitchResets.for(@tracking, nombre)) }
    Rails.logger.info "[KBase] 🔀 El cliente nombró otro valor: #{changes.map { |n, v| "#{n}=#{v}" }.join('; ')}"
    ContactTrackings::EngineTrace.record('variable_por_mensaje', changes)
    ContactTrackings::ConversationVariables.apply!(@tracking, @conversation, resets.merge(changes))
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1', level: 'warning')
    Rails.logger.warn "[KBase] ⚠️ No se pudo revisar el cambio de tema: #{e.message}"
  end

  # Ver KnowledgeBase::LinkGuard: se compara contra todo lo que el modelo vio en el turno.
  def guard_links(reply, messages)
    clean, removed = KnowledgeBase::LinkGuard.call(reply, messages.pluck(:content).join("\n"))
    return reply if removed.empty?

    Rails.logger.warn "[KBase] 🔗 Liga que no está en las fuentes → se quita: #{removed.join(', ')}"
    ContactTrackings::EngineTrace.record('ligas_quitadas', removed.first(5))
    clean
  end

  # El clasificador (@ruta) ya decidió de qué trata el turno, y con esa decisión se eligió
  # la fuente. Pero el prompt del agente lleva las instrucciones de TODAS sus ramas, así que
  # el modelo las ve todas y vuelve a decidir por su cuenta — a veces contradiciendo al
  # router. Medido: con la rama comercial_info ya resuelta y la tabla de precios delante,
  # "quiero cotizar 20 licencias" se contestaba con el guion de la rama de gestión (pedir
  # correo y razón social) en vez de dar la cifra que tenía enfrente.
  #
  # Se le nombra la rama con la descripción que escribió el autor en su propia línea @ruta:
  # el motor no sabe cómo se llaman las secciones del prompt, pero el autor sí las describió
  # ahí, y esas palabras son las que le permiten al modelo emparejarlas.
  #
  # Va SIEMPRE al final del system prompt, después del objetivo. Medido: colgada del prompt
  # y con el objetivo detrás, el modelo daba ya la cifra correcta pero seguía pidiendo datos
  # y cerrando con la etiqueta de gestión, porque el objetivo termina diciéndole que él
  # distinga si es información o gestión — justo lo que esta regla le prohíbe volver a hacer.
  def branch_scope_rule
    return '' if @route.blank?

    label = [@route.name, @route.description].compact_blank.join(' — ')
    <<~RULE.chomp
      RAMA YA DECIDIDA PARA ESTE TURNO: #{label}
      El sistema clasificó el mensaje en esa rama y la información que recibes es la de esa
      rama. De las instrucciones de arriba aplica únicamente las que correspondan a esa rama
      e ignora las de las otras. No vuelvas a clasificar el mensaje ni cambies de rama por tu
      cuenta.
    RULE
  end

  # proyecto@contact_tracking: el historial de KBase (kb_history) trae solo sus propios turnos,
  # no lo que contestó el conversacional ni otros mensajes del equipo, y en una conversación
  # nueva viene vacío. El prompt del agente pide presentarse solo en el primer mensaje, y sin
  # ver la conversación el modelo adivinaba. Medido el 06/11/2026 (cuenta 1128, AGENTE
  # ESCUELA, convs 137-139): a un «Hola» que abría la conversación contestó «¿En qué más le
  # podemos ayudar?» sin presentarse; con «Buen día» sí se presentó.
  FIRST_TURN_NOTE = 'Contexto: es el primer mensaje de la conversación; el equipo todavía no ha escrito nada.'
  LATER_TURN_NOTE = 'Contexto: el equipo ya escribió antes en esta conversación; no es el primer mensaje.'

  # Con la bienvenida combinada va SOLO su nota, sin «es el primer mensaje; el equipo todavía no
  # ha escrito nada»: las dos juntas se contradicen (nadie escribió / tu mensaje lo empieza la
  # bienvenida) y gpt-4o contestaba con la plantilla de «no contamos». Medido el 03/12/2026
  # (Seminuevos Valera, «el kia forte 2021» como primer mensaje, la fila del Forte en primer
  # lugar): «no contamos» en 24 de 55 con las dos notas y en 0 de 35 solo con la de bienvenida,
  # que ya le dice que no se presente; no volvió a saludar en ninguna.
  def conversation_turn_note
    return @conversation_turn_note if defined?(@conversation_turn_note)
    return @conversation_turn_note = nil if agent_system_prompt.nil? || @conversation.nil?
    return @conversation_turn_note = ContactTrackings::WelcomeMessage.model_note(@welcome.text) if @welcome&.pending?

    escribimos = @conversation.messages.where(message_type: :outgoing, private: false).exists?(id: ...@message.id)
    # La bienvenida de este mismo turno sale DESPUÉS del mensaje del cliente: sin esto el
    # modelo creía que nadie había saludado y volvía a presentarse.
    escribimos ||= ContactTrackings::WelcomeMessage.sent?(@tracking, @conversation)
    @conversation_turn_note = escribimos ? LATER_TURN_NOTE : FIRST_TURN_NOTE
  end

  # La regla de [VARIABLES] va en el system prompt, lejos del final, y aquí el último mensaje
  # trae sus propias instrucciones: el modelo no escribía la línea. Medido el 05/11/2026
  # (cuenta 1128, AGENTE ESCUELA, convs 93-123): ninguna respuesta de KBase guardó
  # variables; CARRERA solo se llenaba cuando contestaba el conversacional (-TB). Por eso
  # la conv 59 de producción (cuenta 613) quedó sin variables.
  def variables_reminder
    return if variables_rule.blank?

    'Termina tu respuesta con la línea aparte «VARIABLES: …» con TODAS las variables y su valor después de ' \
      'este turno, como indican las VARIABLES DE ESTA CONVERSACIÓN (si el cliente nombró el dato que guarda una, ' \
      'escríbelo). El sistema la quita; el cliente no la ve.'
  end

  # proyecto@contact_tracking: los valores actuales de la sección [VARIABLES] del agente
  # (ver ContactTrackings::ConversationVariables). nil si no declara variables.
  def variables_rule
    return @variables_rule if defined?(@variables_rule)

    @variables_rule = @tracking && ContactTrackings::ConversationVariables.rule_for(@tracking, @conversation)
  end

  # FUENTE_USADA acopla el texto al link: antes el footer adivinaba a posteriori, por
  # overlap de palabras, cuál de las fuentes había usado el modelo. Ahora lo declara él.
  #
  # La regla de fidelidad se queda corta a propósito. Un agente con complementary_prompt
  # ya suele traer la suya (regla de evidencia, no diagnosticar, nombres exactos) mucho
  # más detallada, y apilar texto sobre un prompt ya largo no hace que se cumpla: medido
  # sobre el mismo caso, gpt-4o-mini ignoraba ambas versiones por igual y gpt-4o las
  # cumplía sin ayuda. Esto es el mínimo que el mecanismo necesita, no un intento de
  # corregir al modelo a fuerza de instrucciones.
  SOURCE_FIDELITY_RULE = <<~RULE

    SOBRE ESAS FUENTES:
    - Llegan por parecido semántico, así que la mejor puede tratar de un tema vecino
      pero distinto al que preguntaron. No adaptes una fuente para que encaje: no
      sustituyas el sujeto de un procedimiento por el de la pregunta.
    - Empieza SIEMPRE tu respuesta con una línea "FUENTE_USADA: n", donde n es el número
      de la [FUENTE n] en la que te basaste. Si no te basaste en ninguna, escribe
      "FUENTE_USADA: 0". Esa línea se elimina antes de mostrarla al cliente.
  RULE

  # "FUENTE_USADA: 2" — la línea que el modelo antepone para declarar en qué fuente se basó.
  USED_SOURCE_RE = /\A\s*FUENTE_USADA:\s*(\d+)\s*\n?/i

  def build_messages(question, context, history)
    system_content = agent_system_prompt || <<~PROMPT.strip
      Eres un agente de soporte de #{@account.name}. Responde preguntas
      de forma conversacional y concisa, como lo haría un experto de soporte.
      - Usa el contenido del foro como referencia, responde con tus propias palabras.
      - Si necesitas más información, haz UNA pregunta de seguimiento.
      - Responde en el mismo idioma que el cliente.
      - No menciones que consultaste un foro o base de conocimiento.
    PROMPT

    system_content += "\n\n#{customer_tone_rule}"
    attachments_hint = ContactTrackings::AgentAttachments.hint(@tracking&.tracking_template)
    system_content += "\n\n#{attachments_hint}" if attachments_hint
    system_content += "\n\nContenido relevante del foro:\n#{context}#{SOURCE_FIDELITY_RULE}" if context.present?
    system_content += "\n\n#{variables_rule}" if variables_rule.present?
    organization_line = Organizations::PromptContext.for(@conversation&.contact) # Plan-Organizaciones O5
    system_content += "\n\n#{organization_line}" if organization_line
    system_content += "\n\n#{branch_scope_rule}" if branch_scope_rule.present?

    messages = [{ role: 'system', content: system_content }]
    history.each do |h|
      messages << { role: 'user',      content: h['q'] }
      messages << { role: 'assistant', content: h['a'] }
    end
    messages << { role: 'user', content: question }
    messages
  end

  # ==============================================================================
  # Footer de fuentes
  # ==============================================================================

  # GPT tiende a imitar el footer de fuentes cuando lo ve en turnos previos del
  # historial (kb_history guardaba la respuesta ya con el footer horneado adentro),
  # generando su propio link — a veces el equivocado — antes de que agreguemos el
  # nuestro. Lo quitamos del texto del modelo para mostrar un solo link, siempre
  # el que resuelve split_declared_source.
  #
  # Los renglones que son solo un link se quitan únicamente en las respuestas del foro
  # (bare_links: true), que son las que llevan footer. En las demás (predefinidas, hojas)
  # el link es parte de la información: «¿Tienes fotos?» perdía la liga del catálogo y
  # «¿Dónde están?» la de Maps (Seminuevos Valera, 20/11/2026). Las ligas que el modelo
  # inventó las sigue quitando guard_links.
  def strip_echoed_sources(text, bare_links: false)
    text.split("\n").reject do |line|
      line.match?(/^\s*📚/) ||
        line.match?(/^\s*fuentes relacionadas:?\s*$/i) ||
        (bare_links && line.match?(%r{^\s*[-*]?\s*https?://\S+\s*$}i))
    end.join("\n").gsub(/\n{3,}/, "\n\n").strip
  end

  # Relleno conversacional que aparece por igual en cualquier respuesta y en cualquier
  # título; contarlo infla el parecido sin decir nada del tema.
  STOPWORDS = %w[
    para como esta este esto pero mas muy todo toda cuando donde desde sobre
    tiene tienes puede puedes hacer favor gracias hola necesito necesitas
    informacion información problema deseas quieres
    que los las con por del una uno sus sin son esa ese hay ver dos the and
  ].to_set.freeze

  # Se cuentan tokens de 3+ con dígitos incluidos: los códigos de error ("Z07", "Z08")
  # y las siglas ("SAE", "PDF") son justo lo que distingue un hilo del de al lado, y
  # con un filtro de solo-letras-de-4+ quedaban invisibles — "Error Z07 licencia de uso
  # no autorizada" y "Error Z08 licencia de uso no autorizada" empataban y ganaba el
  # primero de la lista.
  def significant_words(text)
    text.to_s.downcase.scan(/[a-záéíóúñü0-9]{3,}/).to_set - STOPWORDS
  end

  # Fraccion de las palabras significativas de la respuesta que aparecen en la fuente.
  # Por encima de este valor damos por hecho que la respuesta se escribio desde ahi.
  #
  # Medido sobre "como puedo actualizar a la ultima version", cuya respuesta salio del hilo
  # de instalacion/actualizacion: 0.70 para esa fuente contra 0.15 y 0.05 para las otras dos
  # del mismo contexto.
  USED_SOURCE_COVERAGE = 0.45

  # ...pero la fraccion sola se dispara con respuestas de pocas palabras: "¿Podrias darme mas
  # detalles sobre el tipo de error?" no sale de ningun hilo y aun asi quedo cubierta al 36%
  # por "Solucion al Error ELOGIN", porque con 10 palabras significativas bastan 4 casuales.
  # Una respuesta escrita desde una fuente comparte con ella bastante mas que un puñado de
  # terminos: en el turno bueno fueron 42.
  MIN_COVERED_WORDS = 12

  # Separa la declaración "FUENTE_USADA: n" del texto para el cliente y devuelve el
  # footer de esa misma fuente — la que el modelo dice haber usado, no la que se parezca
  # más. Si declaró 0, el link se ofrece igual pero como "tema relacionado": citarlo bajo
  # "Más información" prometería una respuesta que el texto no da.
  def split_declared_source(answer, sources, question)
    match = answer.to_s.match(USED_SOURCE_RE)
    clean = match ? answer.sub(USED_SOURCE_RE, '').strip : answer.to_s.strip
    return [clean, ''] if sources.empty?

    idx = match ? match[1].to_i : 0
    return declared_footer(clean, sources, idx) if idx.positive? && idx <= sources.size

    undeclared_footer(clean, sources, question, match.present?)
  end

  def declared_footer(clean, sources, idx)
    source = sources[idx - 1]
    Rails.logger.info "[KBase] 🔗 Fuente declarada por el modelo: [#{idx}] '#{source[:title].truncate(40)}'"
    [clean, "\n\n📚 Más información: #{source[:url]}"]
  end

  # Sin marcador utilizable hay que deducir la procedencia. El modelo lo omite en 4 de cada
  # 10 turnos y no es descuido suyo: el prompt del agente le exige abrir con una linea que
  # reconozca lo que dijo el cliente, y el marcador pide esa misma primera linea.
  #
  # La deduccion se hace contra el CUERPO de la fuente, no contra su titulo: el titulo se
  # parece a la pregunta —- lo trajo la busqueda semantica por eso mismo -— y por lo tanto
  # se parece a cualquier respuesta sobre el tema, venga del hilo que venga.
  def undeclared_footer(clean, sources, question, declared_zero)
    best, covered, coverage = best_covering_source(sources, clean)

    if best.present? && coverage >= USED_SOURCE_COVERAGE && covered >= MIN_COVERED_WORDS
      Rails.logger.info "[KBase] 🔗 #{declared_zero ? 'FUENTE_USADA: 0' : 'Sin marcador'} → la respuesta está " \
                        "cubierta al #{(coverage * 100).round}% (#{covered} palabras) por " \
                        "'#{best[:title].truncate(40)}'"
      return [clean, "\n\n📚 Más información: #{best[:url]}"]
    end

    Rails.logger.info "[KBase] 🔗 Ninguna fuente explica la respuesta (máx #{(coverage * 100).round}%, " \
                      "#{covered} palabras) → se cita la más cercana como relacionada"
    related = closest_source(sources, question, clean)
    return [clean, ''] if related.blank?

    [clean, "\n\n🔎 Tema relacionado que quizá te sirva: #{related[:url]}"]
  end

  # La fuente que más palabras de la respuesta explica: la fuente, cuántas palabras explica
  # y qué fracción del total son.
  def best_covering_source(sources, answer)
    words = significant_words(answer)
    return [nil, 0, 0.0] if words.empty?

    sources.map { |source| [source, (words & source_words(source)).size] }
           .max_by(&:last)
           .then { |source, covered| [source, covered, covered.fdiv(words.size)] }
  end

  def source_words(source)
    significant_words("#{source[:title]} #{source[:content]}")
  end

  # La más parecida por overlap. No se le exige un mínimo alto: aquí ya la estamos
  # etiquetando como "relacionada", no como la fuente de la respuesta. Sin ningún término
  # en común no se cita nada.
  def closest_source(sources, question, answer)
    words = significant_words("#{question} #{answer}")
    best  = sources.max_by { |source| (words & significant_words(source[:title])).size }
    return nil unless words.intersect?(significant_words(best[:title]))

    best
  end

  # ==============================================================================
  # Envío de respuesta
  # ==============================================================================

  # La etiqueta final (#gestion, #soporte2...) no es adorno: es lo que dispara las
  # automatizaciones, que filtran por el contenido del mensaje. Si falta, la automatizacion
  # simplemente no corre, y en silencio.
  #
  # Medido sobre 20 turnos: el modelo la omitia en las respuestas que no resuelven nada
  # -- pedir una aclaracion, ir reuniendo datos --, 4 de cada 5 de esos casos. Reforzar la
  # regla en [ETIQUETAS] corrigio eso en la corrida de verificacion (6 de 6, y el modelo
  # eligiendo el grado de soporte por su cuenta), asi que esto NO sustituye al prompt: es
  # la red para cuando se le vuelva a pasar.
  #
  # Solo se AGREGA cuando falta. La que puso el modelo se respeta siempre, porque el la
  # eligio viendo el mensaje y el motor solo conoce la rama -- por eso en soporte conviene
  # declarar el grado mas conservador en la linea @ruta.
  ANY_TAG_RE = /#[a-z0-9_]{3,}/i

  def with_branch_tag(text)
    tag = @route&.hashtag
    return text if tag.blank? || text.blank?

    found = text.scan(ANY_TAG_RE)
    if found.any?
      Rails.logger.info "[KBase] 🏷️ #{found.size} etiqueta(s) del modelo: #{found.join(' ')}" if found.size > 1
      return text
    end

    Rails.logger.info "[KBase] 🏷️ Sin etiqueta → se repone la de la rama '#{@route.name}': #{tag}"
    ContactTrackings::EngineTrace.tag_restored(tag)
    "#{text.rstrip}\n\n#{tag}"
  end

  # proyecto@ai_agent_attachments: el {{nombre}} que escribió el modelo sale como archivo
  # del Agente IA (ver ContactTrackings::AgentAttachments). Antes solo lo hacían las ramas
  # sin fuente, y acá llegaba literal al cliente.
  def send_reply(text)
    text = ContactTrackings::ConversationVariables.settle(@tracking, @conversation, text) if @tracking
    text = ContactTrackings::ReplyMarks.clean(@tracking, text) if @tracking
    text = ContactTrackings::WelcomeMessage.combine(@welcome.take, text) if @welcome&.pending?
    text = ContactTrackings::AgentAttachments.with_route_files(@tracking&.tracking_template, @route&.name, text, @conversation)
    content, attachments = ContactTrackings::AgentAttachments.resolve(@tracking&.tracking_template, text,
                                                                      conversation: @conversation)
    params = { content: content, private: false, ai_agent: ContactTrackings::AgentIdentity.for(@tracking&.tracking_template) }
    params[:attachments] = attachments if attachments.any?
    reply_message = Messages::MessageBuilder.new(bot_user, @conversation, params).perform

    if reply_message.present?
      reply_message.content_attributes[:sentiment_auto_reply] = true
      reply_message.save!
    end

    reply_message
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1')
    Rails.logger.error "[KBase] ❌ Error enviando respuesta: #{e.message}"
    nil
  end

  # ==============================================================================
  # Utilidades
  # ==============================================================================

  # El selector "Modelo de IA" del hook tracking_bot es por inbox y EngineConfig es su
  # única fuente — su cabecera avisa que todo punto que llame a OpenAI desde el motor de
  # Seguimientos debe resolver el modelo por ahí. Este archivo no lo hacía: mandaba
  # gpt-4o-mini por ENV, así que elegir GPT-4o en la pantalla de integraciones no tenía
  # ningún efecto sobre las respuestas de la base de conocimiento. Configuración fantasma,
  # la misma que EngineConfig vino a eliminar.
  def resolved_model
    return ContactTrackings::EngineConfig.model_for(@inbox) if @inbox.present?

    ENV.fetch('OPENAI_GPT_MODEL', ContactTrackings::EngineConfig::DEFAULT_MODEL)
  end

  def call_openai_simple(messages, max_tokens: 600, temperature: 0.5)
    api_key = openai_api_key
    return nil unless api_key

    require 'net/http'
    require 'json'

    uri               = URI('https://api.openai.com/v1/chat/completions')
    http              = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl      = true
    http.read_timeout = 45

    request                  = Net::HTTP::Post.new(uri)
    request['Authorization'] = "Bearer #{api_key}"
    request['Content-Type']  = 'application/json'
    request.body = {
      model: resolved_model,
      messages: messages,
      max_tokens: max_tokens,
      temperature: temperature
    }.to_json

    response = ContactTrackings::OpenaiRequest.perform(http, request, 'KBase')
    return nil if response.nil? || response.body.blank?

    body = JSON.parse(response.body)
    ContactTrackings::EngineTrace.usage(resolved_model, body) # proyecto@diagrama_agente_ia F0
    ContactTrackings::OpenaiRequest.clean(body.dig('choices', 0, 'message', 'content'))
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1')
    Rails.logger.error "[KBase] ❌ Error OpenAI: #{e.message}"
    nil
  end

  def generate_embedding_openai(text)
    api_key = openai_api_key
    return nil unless api_key

    uri               = URI('https://api.openai.com/v1/embeddings')
    http              = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl      = true
    http.read_timeout = 10

    request                  = Net::HTTP::Post.new(uri)
    request['Authorization'] = "Bearer #{api_key}"
    request['Content-Type']  = 'application/json'
    request.body = { model: 'text-embedding-3-small', input: text }.to_json

    response = http.request(request)
    return nil unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body).dig('data', 0, 'embedding')
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_1')
    Rails.logger.error "[KBase] ❌ Error embedding: #{e.message}"
    nil
  end

  def bot_user
    @account.users.first ||
      AccountUser.where(account_id: @account.id).first&.user ||
      User.first
  end

  # Cada cuenta usa su propia integración OpenAI (sin fallback a ENV global, multi-tenant).
  def openai_api_key
    hook = @account.hooks.find_by(app_id: 'openai', status: 'enabled')
    hook&.settings&.dig('api_key').presence
  end

  def kbase_setting(key)
    self.class.kbase_setting(@account, key)
  end
end

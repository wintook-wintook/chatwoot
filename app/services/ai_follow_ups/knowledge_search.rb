# frozen_string_literal: true

# Seguimiento IA — lo que el agente consulta: las RESPUESTAS PREDEFINIDAS de la empresa
# (herramienta buscar_respuesta_predefinida). Lo demás que sabe del cliente es su nota IA,
# que va directo en el prompt (AiFollowUps::Prompt). Decisión del usuario 2026-11-06: nada de
# artículos, documentos, hojas ni páginas web.
#
#   search = AiFollowUps::KnowledgeSearch.new(account: account)
#   search.canned_available? → hay predefinidas que puede usar
#   search.canned(pregunta)  → resultados
#
# Primero por significado (embeddings de knowledge_items de la fuente «Respuestas
# predefinidas»); si no hay nada vectorizado o no encuentra, por palabras en canned_responses.
# Las que son prompt o llevan instrucciones (content_is_prompt / content_prompts, como en el
# motor de siempre: KnowledgeBase::CannedPrompt) se entregan con las instrucciones aparte,
# marcadas como internas.
#
# proyecto@predefinidas_que_contestan: lo que se guarda es lo que llega (MAX_CHARS y
# MAX_PROMPT_CHARS, los mismos topes del formulario) y, en las cuentas con la selección
# prendida, la búsqueda es la de buscar y escoger (KnowledgeBase::Selection), igual que en el
# motor de siempre.
class AiFollowUps::KnowledgeSearch < Cases::Ai::BaseService
  LIMIT = 3
  THRESHOLD = 0.25
  MAX_CHARS = CannedResponse::MAX_AGENT_CHARS
  MAX_PROMPT_CHARS = CannedResponse::MAX_PROMPT_CHARS
  CANNED = 'canned_response'
  # conversation: la plática (una del probador puede forzar la búsqueda, ver
  # KnowledgeBase::Selection.enabled?).
  # subjects / recent (Motor 2.0, 2026-12-10): el sujeto en curso («Derecho») y los últimos mensajes, para que el
  # selector no escoja la ficha de otro sujeto cuando la pregunta no lo nombra («¿y cuánto cuesta?»), como en el 1.0.
  # Sin ellos (Seguimiento IA), igual que siempre.
  def initialize(account:, conversation: nil, subjects: [], recent: '')
    super(account: account)
    @conversation = conversation
    @subjects = Array(subjects).map { |s| s.to_s.squish }.compact_blank.uniq
    @recent = recent.to_s
  end

  # Lo que escogió la última búsqueda con selección, para la traza (Motor2::Skills::Knowledge).
  attr_reader :last_selection

  STOPWORDS = %w[
    el la los las un una unos unas de del al a en y o u que qué con por para como cómo es son se su sus
    lo le les me mi mis tu tus te nos ya hay muy mas más pero si sí no cual cuál cuando cuándo donde dónde
    tienen tiene tengo quiero quisiera puedo pueden favor hola buenas buenos dias días tardes noches
  ].to_set.freeze

  # Hay predefinidas y, si la cuenta configuró su fuente, que esté activa.
  def canned_available?
    source = @account.knowledge_sources.find_by(source_type: CANNED)
    return false if source && source.status != 'active'

    @account.canned_responses.exists?
  end

  def canned(question)
    return { error: 'Falta la pregunta.' } if question.blank?
    return { results: [], note: 'La empresa no tiene respuestas predefinidas disponibles.' } unless canned_available?

    responses = find(question)
    return { results: [], note: 'No hay respuesta predefinida para eso. No lo inventes.' } if responses.empty?

    { results: responses.map { |c| canned_result(c) } }
  end

  private

  def selection_summary(candidates, result)
    { candidatas: candidates.size, ninguna: result[:none], falta: result[:missing].presence,
      escogidas: result[:chosen].map { |c| c.item.title.to_s.truncate(120) } }
  end

  # Con la selección prendida, buscar y escoger; si está apagada o falla, la de siempre.
  def find(question)
    responses = selected(question) if KnowledgeBase::Selection.enabled?(@account, @conversation)
    responses.nil? ? (semantic(question).presence || keyword(question)) : responses
  end

  # Buscar y escoger: [] si la IA no escogió ninguna; nil si falló (→ la búsqueda de siempre).
  def selected(question)
    scope = KnowledgeItem.where(account_id: @account.id, source_type: CANNED)
    candidates = KnowledgeBase::Candidates.new(scope, queries: [question], question: question, subjects: @subjects,
                                                      embed: ->(texto) { embed(texto) }).call
    result = KnowledgeBase::Selector.new(@account).call(question: question, candidates: candidates, conversation: @recent,
                                                        subjects: @subjects)
    return nil if result.nil?

    @last_selection = selection_summary(candidates, result)

    ids = result[:chosen].map { |c| c.item.source_id }
    @account.canned_responses.where(id: ids).index_by(&:id).values_at(*ids).compact
  end

  def semantic(question)
    scope = KnowledgeItem.where(account_id: @account.id, source_type: CANNED).where.not(embedding: nil)
    return [] unless scope.exists?

    vector = embed(question.to_s.first(500))
    return [] if vector.blank?

    ids = scope.search_by_embedding(vector, limit: LIMIT, threshold: THRESHOLD).map(&:source_id).uniq.first(LIMIT)
    @account.canned_responses.where(id: ids).index_by(&:id).values_at(*ids).compact
  end

  # Por palabras: cada palabra significativa suma; gana la que más tenga.
  def keyword(question)
    words = terms(question)
    return [] if words.empty?

    score = words.map { |w| "(CASE WHEN #{match_sql(w)} THEN 1 ELSE 0 END)" }.join(' + ')
    @account.canned_responses.where(words.map { |w| "(#{match_sql(w)})" }.join(' OR '))
            .reorder(Arel.sql("#{score} DESC")).limit(LIMIT).to_a
  end

  def terms(question)
    question.to_s.downcase.scan(/[[:alnum:]]+/).reject { |w| w.size < 3 || STOPWORDS.include?(w) }.uniq.first(8)
  end

  def match_sql(word)
    %w[canned_responses.short_code canned_responses.content].map do |column|
      ActiveRecord::Base.sanitize_sql_array(["#{column} ILIKE ?", "%#{word}%"])
    end.join(' OR ')
  end

  def canned_result(canned)
    # clase: general | ficha (de un solo sujeto: no la uses para otro) | objecion.
    base = { codigo: canned.short_code, clase: canned.try(:kind) }.compact
    if canned.content_is_prompt
      base.merge(tipo: 'instrucciones', instrucciones_internas: canned.content.to_s.first(MAX_CHARS))
    elsif canned.content_prompts.present?
      base.merge(tipo: 'informacion_con_instrucciones', informacion: canned.content.to_s.first(MAX_CHARS),
                 instrucciones_internas: canned.content_prompts.to_s.first(MAX_PROMPT_CHARS))
    else
      base.merge(tipo: 'informacion', informacion: canned.content.to_s.first(MAX_CHARS))
    end
  end
end

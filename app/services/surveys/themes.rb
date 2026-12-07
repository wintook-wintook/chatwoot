# frozen_string_literal: true

# Plan-Encuestas — los comentarios abiertos con IA: tono (positive · neutral · negative) y de 1 a 3 temas cortos
# («tiempo de entrega», «trato del técnico»). Reusa los temas que la cuenta ya tiene para que se junten en Resultados.
# Con la llave de la cuenta o la de Kontrolya (Kontrolya::AiTrial). Sin IA no hace nada.
#
#   Surveys::Themes.new(account).call(responses)
class Surveys::Themes < Cases::Ai::BaseService
  BATCH = 20
  SENTIMENTS = %w[positive neutral negative].freeze
  SYSTEM = <<~TEXT
    Clasificas comentarios de clientes de una empresa en México. Para cada comentario da su tono (positive, neutral o
    negative) y de 1 a 3 temas cortos en español (2 a 4 palabras, minúsculas, sin el nombre de la empresa). Si un tema de
    la lista EXISTENTES encaja, úsalo tal cual. Contesta SOLO JSON: {"items":[{"id":1,"sentiment":"negative","themes":["tiempo de entrega"]}]}
  TEXT

  def call(responses)
    list = Array(responses).select { |r| r.comment.present? }
    list.each_slice(BATCH) { |slice| classify(slice) }
  end

  private

  def model = AiModels::DALI_ANALYSIS

  def classify(slice)
    out = chat(system: SYSTEM, user: payload(slice), json: true, max_tokens: 900)
    Array(out.to_h['items']).each do |item|
      response = slice.find { |r| r.id == item['id'].to_i }
      next unless response

      themes = Array(item['themes']).map { |t| t.to_s.downcase.squish.first(40) }.compact_blank.uniq.first(3)
      response.update_columns(sentiment: item['sentiment'].to_s.presence_in(SENTIMENTS), themes: themes) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def payload(slice)
    known = SurveyResponse.where(account_id: @account.id).where.not(themes: []).limit(300).pluck(:themes).flatten.tally
                          .sort_by { |_t, n| -n }.first(40).map(&:first)
    { existentes: known, comentarios: slice.map { |r| { id: r.id, texto: r.comment.first(800) } } }.to_json
  end
end

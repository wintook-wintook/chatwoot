# frozen_string_literal: true

# Asistente (Dali) — Plan-Encuestas: «¿cómo nos califican?», «¿qué técnico sale mejor calificado?», «¿de qué se quejan?».
# Reutiliza Surveys::Report (Clientes › Opinión de clientes). Quien no ve todo (Clientes o Servicio en «Todo» o «Ver»),
# solo las respuestas que lo califican a él. Solo con el módulo Encuestas. Se incluye en Assistant::Tools.
module Assistant::SurveyTools
  SURVEY_READ_TOOLS = %w[survey_summary].freeze
  SURVEY_PERIODS = { 'week' => 7, 'month' => 30, 'quarter' => 90, 'year' => 365 }.freeze

  SURVEY_OFF = { available: false, hint: 'Las encuestas son del módulo Encuestas (Ajustes › Tu empresa › Módulos).' }.freeze
  SURVEY_SEE_ALL = %w[all view].freeze

  def tool_survey_summary(args)
    return SURVEY_OFF unless @account.capability?(:surveys)

    days = SURVEY_PERIODS.fetch(args['period'].to_s, 30)
    sees_all = @grant.admin? || %i[clients service].any? { |area| SURVEY_SEE_ALL.include?(@grant.level(area)) }
    report = Surveys::Report.new(@account, from: days.days.ago, user_ids: (sees_all ? nil : [@user.id])).call
    report.slice(:summary, :by_person, :by_survey, :themes, :recovery).merge(
      period: "últimos #{days} días", only_yours: !sees_all, comments: report[:comments].first(8), page: 'Clientes › Opinión de clientes',
      note: 'NPS de -100 a 100 (promotores menos detractores); satisfacción de 1 a 5; facilidad de 1 a 7. Cuéntalo corto: ' \
            'la cifra, cómo va, quién sale mejor y peor, de qué se quejan y si se recuperó a los de calificación baja.'
    )
  end
end

# frozen_string_literal: true

# Asistente (Dali) — Plan-Encuestas: «¿cómo nos califican?», «¿qué técnico sale mejor calificado?», «¿de qué se quejan?».
# Reutiliza Surveys::Report (Clientes › Opinión de clientes). Quien no ve todo (Clientes o Servicio en «Todo» o «Ver»),
# solo las respuestas que lo califican a él. Solo con el módulo Encuestas. Se incluye en Assistant::Tools.
module Assistant::SurveyTools
  SURVEY_READ_TOOLS = %w[survey_summary contact_survey_diagnosis].freeze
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

  # 2026-12-08: el diagnóstico de UN cliente con todo lo que ha contestado (el mismo de su pestaña Encuestas). Usa el
  # guardado si no hay respuestas nuevas (no gasta IA); con refresh o respuestas nuevas, lo rehace.
  def tool_contact_survey_diagnosis(args)
    return SURVEY_OFF unless @account.capability?(:surveys)

    contact = contacts.find(args['contact_id'])
    data = survey_diagnosis(contact, ActiveModel::Type::Boolean.new.cast(args['refresh']))
    return { available: false, hint: "#{contact.name} no ha contestado encuestas." } unless data

    data.merge(contact: contact.name, page: 'Contactos › el contacto › pestaña Encuestas',
               note: 'status: happy=contento, neutral, at_risk=en riesgo, upset=molesto. Cuéntalo corto: cómo está, qué le ' \
                     'gusta, qué le molesta y qué hacer.')
  end

  private

  def survey_diagnosis(contact, refresh)
    service = Surveys::ContactDiagnosis.new(account: @account)
    saved = service.stored(contact)
    return saved if saved && saved['new_responses'].to_i.zero? && !refresh

    service.responses(contact).exists? ? service.call(contact) : nil
  end
end

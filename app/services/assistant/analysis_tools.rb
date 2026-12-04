# frozen_string_literal: true

# Asistente (Dali) — conversation_analysis(from, to, sample_size): «dame un análisis de las conversaciones». Lee una
# muestra de las conversaciones del período con Cases::Ai::ConversationAnalyst (lo mismo que Informes › Análisis de
# conversaciones) y Dali lo cuenta como informe. Cuesta tokens: solo cuando lo piden.
# Lo pueden pedir los mismos que ven Mi negocio (administrador, Supervisor, Consulta o autorizados) y con la IA de
# «Análisis de conversaciones» prendida. Se incluye en Assistant::Tools.
module Assistant::AnalysisTools
  ANALYSIS_READ_TOOLS = %w[conversation_analysis].freeze
  ANALYSIS_DEFAULT_DAYS = 7

  def tool_conversation_analysis(args)
    refusal = analysis_refusal
    return refusal if refusal

    range = analysis_range(args)
    result = Cases::Ai::ConversationAnalyst.new(account: @account).analyze(range: range, limit: args['sample_size'])
    return { available: false, hint: 'No se pudo analizar. Intenta de nuevo en un momento.' } unless result

    { analysis: result, period: "#{range.first.to_date.iso8601} a #{range.last.to_date.iso8601}",
      page: 'Informes › Análisis de conversaciones',
      note: 'Cuéntalo como informe breve por bloques (de qué hablan, quejas, ventas que se escapan, clientes molestos) ' \
            'citando los #número de conversación; al final, la pantalla para verlo completo.' }
  end

  private

  def analysis_refusal
    unless CaseSetting.for_account(@account).business_summary_visible_to?(@user)
      return { available: false, hint: 'El análisis de conversaciones es para administradores y supervisores.' }
    end

    unless CaseAiConfig.for_account(@account).active?(:conversation_analysis)
      return { available: false, hint: 'La IA de «Análisis de conversaciones» está apagada. Un administrador la prende en ' \
                                       'Ajustes › Casos y etapas › Inteligencia artificial.' }
    end

    { available: false, hint: 'Falta configurar la integración de OpenAI.' } unless Cases::Ai::ConversationAnalyst.new(account: @account).available?
  end

  def analysis_range(args)
    till = @zone.parse(args['to'].to_s)&.end_of_day || @zone.now
    from = @zone.parse(args['from'].to_s)&.beginning_of_day || (till - ANALYSIS_DEFAULT_DAYS.days).beginning_of_day
    from..till
  end
end

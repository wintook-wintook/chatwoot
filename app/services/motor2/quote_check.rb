# frozen_string_literal: true

# Motor 2.0 — «Atención a clientes» › Comercial: pidió una cotización y contestó con precios sueltos sin armarla
# (Motor2::Skills::Quote#cotizar). Se le pide una vez que la arme (o que pregunte qué o cuántos, si falta) y se manda
# lo que conteste. Lo corre Motor2::QuestionGuard#guard_turn; lo incluye Motor2::Runner.
module Motor2::QuoteCheck
  NO_QUOTE = 'Pidió una cotización y no la armaste. Si ya sabes qué servicios o productos y cuántos, llama cotizar ahora y ' \
             'contesta con lo que regrese (folio y total); si falta qué o cuántos, pregúntalo en una pregunta.'

  QUOTE_TOOLS = %w[cotizar agregar_a_cuenta quitar_de_cuenta ver_cuenta].freeze # con «su cuenta», agregar también cuenta

  private

  def ensure_quote(messages, text)
    return say_quote(text) unless quote_pending?

    @trace.event(:revision, 'pidió cotización y no la armó')
    messages << { role: 'assistant', content: text } << { role: 'system', content: NO_QUOTE }
    again = clean(run(messages))
    say_quote(again.present? && !unsourced?(again) ? again : text)
  end

  # Campañas: la armó y solo contestó el precio («cuesta $990»), sin decirle que su cotización ya va (2026-12-14).
  QUOTE_GOES = { 'send' => ['Te mando tu cotización por aquí.', 'Le mando su cotización por aquí.'],
                 'draft' => ['Ya pedí tu cotización: una persona del equipo te la manda en un momento.',
                             'Ya pedí su cotización: una persona del equipo se la manda en un momento.'] }.freeze

  def say_quote(text)
    return text unless @mode == :reply && campaign? && text.present? && !text.match?(/cotizaci[oó]n/i) && quoted_now?

    question = text[/\s*¿[^¿?]*\?\s*\z/].to_s
    "#{text.delete_suffix(question).rstrip} #{speak(QUOTE_GOES.fetch(@config.function.quote_mode.to_s, QUOTE_GOES['draft']))}#{question}"
  end

  def quoted_now? = @trace.tools.any? { |t| t['name'] == 'cotizar' && t['ok'] }

  def quote_pending?
    return false unless @mode == :reply && @decision.nil? && find_skill('quote')

    asked_quote? && @trace.tools.none? { |t| QUOTE_TOOLS.include?(t['name']) }
  end

  def asked_quote?
    return @last_customer.to_s.match?(/\b(?:cot[ií]za|cotizaci[oó]n|presupuesto)/i) if campaign?

    areas = find_skill('areas')
    areas.present? && areas.area_key == 'sales' && areas.now['gestion'] == 'cotizacion'
  end
end

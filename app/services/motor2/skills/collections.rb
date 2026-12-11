# frozen_string_literal: true

# «Cobranza» — lo que hace el agente de cobranza con la cartera (Motor2::Functions::Collections):
#   resumen_de_saldo   el «Resumen de saldo pendiente» tal cual (montos y fechas los pone el código)
#   registrar_promesa  «pago el viernes» → PaymentPromise (no se le cobra hasta esa fecha)
#   ya_pague           «ya pagué» → PaymentClaim con el comprobante; sus facturas dejan de cobrarse hasta que el
#                      cobrador lo valide o lo rechace
#   aclarar_factura    «esa factura está mal» → la factura en aclaración (no se cobra) y un caso para el área
# En «Probar» no se guarda nada.
class Motor2::Skills::Collections < Motor2::Skills::Base
  MAX_PROMISE_DAYS = 60

  def self.key = 'collections'

  def on? = config.skill_on?(key) && function.is_a?(Motor2::Functions::Collections)

  def tools
    [fn('resumen_de_saldo', 'El resumen de lo que debe (facturas, vencimientos y total), para mandárselo tal cual.', {}, []),
     fn('registrar_promesa', 'Dijo en qué fecha paga: registra la promesa de pago.',
        { fecha: { type: 'string', description: 'AAAA-MM-DD' }, monto: { type: 'number' }, nota: STR }, %w[fecha]),
     fn('ya_pague', 'Dice que ya pagó (de preferencia con el comprobante que mandó): lo pasa a cobranza para validarlo.',
        { monto: { type: 'number' }, nota: STR }, %w[nota]),
     fn('aclarar_factura', 'Dice que una factura está mal (no la reconoce, monto equivocado…): la pone en aclaración.',
        { folio: STR, motivo: STR }, %w[folio motivo])]
  end

  def instructions
    "- Hoy es #{Date.current.strftime('%Y-%m-%d')}: convierte «el viernes», «el 15» en fecha AAAA-MM-DD para registrar_promesa."
  end

  # 2026-12-08: preguntó cuánto debe y el modelo no le dio el resumen (le ofrecía los datos para pagar): se le pone el
  # resumen tal cual lo arma el código, antes de lo que contestó.
  BALANCE_ASKED = Regexp.union(/cu[aá]nto\s+(le\s+)?(debo|es\s+lo\s+que\s+debo|tengo\s+que\s+pagar|llevo)/i,
                               /mi\s+saldo|qu[eé]\s+(facturas|debo)|cu[aá]l\s+es\s+mi\s+(saldo|deuda)/i)

  # Preguntó su saldo (o el modelo lo pidió con resumen_de_saldo) y no se lo puso: va el resumen tal cual (a veces
  # llamaba la herramienta y luego solo ofrecía los datos para pagar).
  def polish(reply)
    reply = without_false_promise(reply)
    return reply unless @turn.mode == :reply && customer && reply.to_s.exclude?('Total:')
    return reply unless balance_asked? || trace.tools.any? { |t| t['name'] == 'resumen_de_saldo' }

    "#{Receivables::Summary.new(customer).text}\n\n#{reply}".strip
  end

  def balance_asked? = @turn.last_customer.to_s.match?(BALANCE_ASKED)

  def without_false_promise(reply)
    return reply if trace.tools.any? { |t| t['name'] == 'ya_pague' && t['ok'] } || !reply.to_s.match?(NO_CHARGE)

    reply.to_s.gsub(NO_CHARGE, '').gsub(/[ \t]{2,}/, ' ').strip
  end

  # 2026-12-08: dice que ya pagó: si lo repite (insiste) o mandó el comprobante, se registra en este turno; y no se le
  # promete «no te volveremos a cobrar» sin haberlo registrado con ya_pague.
  PAID = /ya\s+(lo\s+|la\s+|les\s+)?(pagu[eé]|pagamos|pag[oó]|hice\s+el\s+pago|realic[eé]\s+el\s+pago|deposit[eé]|transfer[ií])/i
  NO_CHARGE = /[^.!?\n]*no\s+(te\s+|le\s+|les\s+)?(volveremos|vamos)\s+a\s+cobrar[^.!?\n]*[.!]?/i

  def prepare(history)
    said = Array(history).select { |m| m[:role].to_s == 'user' }.map { |m| m[:content].to_s }
    @paid_said = said.count { |text| text.match?(PAID) }
    @paid_now = said.last.to_s.match?(PAID)
  end

  # Lo que decide el cobrador (descuento, convenio, quita, estado de cuenta formal, factura en PDF): se pasa, sin decirle
  # si hay o no (2026-12-08: llegó a contestar «no contamos con descuentos»).
  FOR_COLLECTOR = Regexp.union(/descuento|rebaja|convenio|quita|plazos|parcialidades/i,
                               /estado\s+de\s+cuenta|factura\s+en\s+pdf|hablar\s+con\s+(alguien|una\s+persona)/i)

  def turn_note
    if @turn.last_customer.to_s.match?(FOR_COLLECTOR)
      return 'Pidió algo que decide el cobrador (descuento, convenio, plazos, estado de cuenta formal…): llama pasar_a_humano ' \
             'AHORA y dile que su ejecutivo de cobranza se lo revisa. No le digas si hay o no.'
    end
    return nil unless @paid_now && @paid_said.to_i >= 2

    'Ya te dijo DOS veces que pagó: llama ya_pague AHORA (con lo que dijo en nota) y dile que cobranza lo revisa y que mientras ' \
      'no le volveremos a cobrar esas facturas; si después tiene el comprobante, que lo mande.'
  end

  def call(name, args)
    case name
    when 'resumen_de_saldo' then summary
    when 'registrar_promesa' then promise(args)
    when 'ya_pague' then claim(args)
    else dispute(args)
    end
  end

  private

  def function = config.function

  def customer = @customer ||= function.customer_for(@turn.conversation)

  def summary
    return { error: 'No está en la cartera: no le des montos; pásalo al cobrador.' } unless customer

    { texto: Receivables::Summary.new(customer).text, nota: 'Mándale este resumen tal cual (puedes poner una frase antes).' }
  end

  def promise(args)
    date = Date.iso8601(args['fecha'].to_s)
    return { error: "La fecha no puede ser antes de hoy (#{Date.current})." } if date < Date.current
    return { error: "Una promesa de más de #{MAX_PROMISE_DAYS} días la decide el cobrador: pásalo." } if date > MAX_PROMISE_DAYS.days.from_now
    return { error: 'No está en la cartera.' } unless customer

    save_promise(date, args) unless test?
    @turn.decide('promise', "#{I18n.l(date, format: '%d/%m/%Y')}#{amount_text(args['monto'])}")
    { ok: true, nota: "Quedó la promesa para el #{I18n.l(date, format: '%d/%m/%Y')}: confírmasela en una frase y agradece." }
  rescue Date::Error
    { error: 'Escribe la fecha como AAAA-MM-DD.' }
  end

  def save_promise(date, args)
    customer.payment_promises.pending.update_all(status: 'broken', updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    customer.payment_promises.create!(account_id: customer.account_id, conversation_id: @turn.conversation&.id, promised_on: date,
                                      amount: args['monto'].presence, note: args['nota'].to_s.first(250).presence)
  end

  def claim(args)
    return { error: 'No está en la cartera: pásalo al cobrador.' } unless customer

    save_claim(args) unless test?
    @turn.decide('claim', "#{args['nota']}#{amount_text(args['monto'])}")
    { ok: true, nota: 'Listo: dile que cobranza revisa su comprobante y que mientras no le volveremos a cobrar esas facturas.' }
  end

  def save_claim(args)
    message = proof_message
    customer.payment_claims.create!(account_id: customer.account_id, conversation_id: @turn.conversation&.id, message_id: message&.id,
                                    amount: args['monto'].presence, note: args['nota'].to_s.first(250))
    customer.receivables.collectable.update_all(claimed_at: Time.current, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  # El último mensaje del cliente con archivo (foto o PDF del comprobante).
  def proof_message
    conversation = @turn.conversation
    conversation && conversation.messages.incoming.joins(:attachments).reorder(created_at: :desc).first
  end

  def dispute(args)
    return { error: 'No está en la cartera: pásalo al cobrador.' } unless customer

    receivable = customer.receivables.where(status: 'open').find_by('LOWER(folio) = ?', args['folio'].to_s.strip.downcase)
    return { error: "No veo la factura #{args['folio']} en lo que debe: pregúntale el folio tal cual." } unless receivable

    receivable.update!(disputed_at: Time.current) unless test?
    @turn.decide('dispute', "Factura #{receivable.folio}: #{args['motivo']}")
    { ok: true, nota: 'Listo: dile que el área revisa esa factura y que no se la cobraremos mientras tanto.' }
  end

  def amount_text(amount) = amount.present? ? " por #{Receivables::Summary.money(amount)}" : ''
end

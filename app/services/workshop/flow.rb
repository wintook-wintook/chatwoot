# Plan-Servicio-Taller-Equipos T3/T4 — la orden de taller avanza sola:
#   cotización enviada            Recibido / En diagnóstico → Esperando autorización
#   cotización aceptada           → Esperando refacción (si hay refacciones pedidas sin llegar) o → En reparación
#   llegó la última refacción     Esperando refacción → En reparación, y se le avisa al cliente
#   Listo para entregar           se le avisa al cliente (con el total)
#   Entregado                     guarda la garantía (Workshop::Warranty)
# Solo órdenes de taller (CaseType#workshop?). Nunca rompe lo que lo llamó.
module Workshop::Flow
  EARLY = %w[open classified assigned in_diagnosis].freeze
  AUTHORIZING = %w[open classified assigned in_diagnosis waiting_on_customer].freeze

  module_function

  # Quotes::StatusService, después de cambiar el estado de la cotización.
  def quote_changed(quote, to)
    order = quote.origin_ticket
    return unless order&.workshop?

    case to.to_s
    when 'sent' then waiting_authorization(order, quote)
    when 'won' then after_authorized(order, quote) if AUTHORIZING.include?(order.status)
    end
  rescue StandardError => e
    Rails.logger.error("[Workshop::Flow] cotización #{quote.id}: #{e.message}")
  end

  def waiting_authorization(order, quote)
    return unless EARLY.include?(order.status)

    move!(order, 'waiting_on_customer', reason: "Cotización #{quote.folio} enviada: esperando autorización")
  end

  def after_authorized(order, quote)
    if order.part_orders.pending.exists?
      move!(order, 'waiting_on_third_party', reason: "Cotización #{quote.folio} autorizada: esperando refacción")
    else
      move!(order, 'in_progress', reason: "Cotización #{quote.folio} autorizada")
    end
  end

  # Workshop::Parts, al marcar que llegó una refacción.
  def part_arrived(order, part, actor: nil)
    Workshop::Notifier.new(order, actor: actor).notify(:part_arrived, part: part.description)
    return unless order.status == 'waiting_on_third_party' && !order.part_orders.pending.exists?

    move!(order, 'in_progress', reason: 'Llegaron las refacciones', actor: actor)
  rescue StandardError => e
    Rails.logger.error("[Workshop::Flow] refacción #{part.id}: #{e.message}")
  end

  # WorkshopOrder (después de guardar un cambio de estado).
  def status_changed(order)
    case order.status
    when 'resolved' then Workshop::Notifier.new(order).notify(:ready)
    when 'closed' then Workshop::Warranty.stamp!(order)
    end
  rescue StandardError => e
    Rails.logger.error("[Workshop::Flow] orden #{order.id}: #{e.message}")
  end

  # Al estado y a la primera etapa del tipo que lo cubre (como el tablero).
  def move!(order, status, reason:, actor: nil)
    column = order.case_type.case_type_columns.ordered.detect { |c| c.statuses.include?(status) }
    CaseTicket.transaction do
      order.transition!(status, actor: actor, reason: reason, force: true) unless order.status == status
      order.update!(case_type_column_id: column.id) if column && order.case_type_column_id != column.id
    end
  end
end

# Soporte eficiente · F8, Visitas de campo: «no le llegó la visita al técnico», «no le aparece en Mis visitas», «no me deja terminar la
# orden». Las mismas condiciones que Field::{Route,Messages} y ServiceReportable, sin mandar nada:
#   …call(ticket: 'ORD-0012') → la orden a fondo · …call(person: 'Pedro') → un técnico · …call → las órdenes sin visita o sin técnico
class Support::Checks::Rules::Field < Support::Checks::Rules::Base
  MODULE_KEY = 'field'.freeze
  VISITS = 'Mis visitas'.freeze
  USERS = 'Ajustes › Usuarios'.freeze
  DONE = %w[closed cancelled].freeze

  def call(ticket: nil, person: nil)
    raise ArgumentError, 'Tu rol no entra a las órdenes de trabajo.' unless @grant.case_area_allowed?
    return report('Visitas de campo', [module_off]) unless @account.capability?(:field)
    return report_order(find_order(ticket)) if ticket.present?
    return report_person(find_person(person)) if person.present?

    report('Órdenes en campo', overview)
  end

  private

  def orders = @grant.case_tickets(@account.case_tickets).where(case_type_id: @account.case_types.where(case_class: :work_order).select(:id))
  def where = "La orden #{@order.folio}"

  def module_off
    finding('module_off', 'fail', '«Servicio en campo» está apagado para tu empresa', action: 'Que un Administrador lo prenda.',
                                                                                      where: 'Ajustes › Tu empresa › Módulos')
  end

  def find_order(value)
    scope = @grant.case_tickets(@account.case_tickets)
    text = value.to_s.strip
    found = scope.find_by(folio: text.upcase) || (text.match?(/\A\d+\z/) && scope.find_by(id: text))
    found || raise(ArgumentError, "No encontré la orden «#{text}» entre las que ves. Dime su folio.")
  end

  # La visita de otra persona, solo quien reparte el trabajo (como «Ver su ruta»).
  def find_person(name)
    found = @account.users.where('users.name ILIKE :name OR users.email = :email', name: like(name), email: name.to_s.strip.downcase).order(:id).first
    raise ArgumentError, "No encontré a «#{name}» en tu equipo." unless found
    return found if found.id == @user.id || ::Field::DispatchAccess.allowed?(@grant)

    raise ArgumentError, 'Solo quien reparte las visitas puede revisar las de otra persona.'
  end

  def overview
    open = orders.where.not(status: DONE + ServiceReportable::COMPLETION_STATUSES)
    return [finding('none', 'ok', 'No tienes órdenes de trabajo abiertas a la vista')] if open.none?

    missing = open.where(assignee_id: nil).count
    visited = CaseMeeting.active.where(starts_at: today.in_time_zone(@zone)..).where.not(case_ticket_id: nil)
    waiting = open.where.not(id: visited.select(:case_ticket_id)).count
    [finding('overview', missing.positive? ? 'warn' : 'ok', "#{open.count} órdenes abiertas: #{missing} sin técnico y #{waiting} sin visita próxima",
             action: 'Dime el folio de la orden y la reviso a fondo.', where: 'Agendar visitas')]
  end

  # ---- una orden ----
  def report_order(order)
    @order = order
    return report("El caso #{order.folio}", [not_order]) unless order.work_order?
    return report("La orden #{order.folio}", [closed_order]) if DONE.include?(order.status)

    report("La orden #{order.folio}", [technician_findings, visit_findings, finish_finding])
  end

  def not_order
    finding('not_order', 'fail', 'Este caso no es una orden de trabajo: no tiene visita de campo',
            detail: 'Solo las órdenes de trabajo salen en «Mis visitas».',
            action: 'Crea una orden de trabajo desde el caso.')
  end

  def closed_order
    finding('closed', 'fail', "La orden está #{@order.status == 'closed' ? 'cerrada' : 'cancelada'}: ya no sale en «Mis visitas»",
            action: 'Si todavía falta trabajo, reábrela.', where: where)
  end

  def technician_findings
    user = @order.assignee
    unless user
      return [finding('no_technician', 'fail', 'La orden no tiene técnico: por eso no le llega a nadie', action: 'Asígnala en «Agendar visitas».',
                                                                                                         where: 'Agendar visitas')]
    end

    [access_finding(user), notice_findings(user)]
  end

  # Con «solo lo suyo» la ve porque es suya; sin Servicio, no la ve.
  def access_finding(user)
    account_user = @account.account_users.find_by(user_id: user.id)
    return if account_user && Access::Grant.for(account_user).case_tickets(@account.case_tickets).exists?(id: @order.id)

    finding('no_access', 'fail', "El rol de #{user.name} no le deja ver esta orden", action: 'Ponle el rol «Técnico», o acceso a Servicio en su rol.',
                                                                                     where: USERS)
  end

  # Asignar no manda WhatsApp: eso es «Enviar al técnico», y sale por la conversación de su contacto.
  def notice_findings(user)
    conversation = ::Field::Messages.new(@order, @user).technician_conversation
    return [contact_finding(user)] unless conversation

    message = message_with("/campo/visita/#{@order.id}", conversation.contact_id)
    return [message_finding(message, "El aviso de la visita a #{user.name}")] if message

    [finding('not_notified', 'warn', "A #{user.name} no se le ha mandado la visita por WhatsApp",
             detail: 'Asignar la orden no le manda mensaje; solo le aparece en «Mis visitas».', action: 'Abre la orden y dale «Enviar al técnico».',
             where: where), closed_window(conversation, 'se la mandas')]
  end

  def contact_finding(user)
    linked = @account.account_users.find_by(user_id: user.id)&.agent_contact
    title = linked ? "El contacto de #{user.name} no tiene ninguna conversación" : "#{user.name} no tiene su contacto de WhatsApp puesto"
    finding('no_contact', 'fail', title,
            detail: 'Sin eso, «Enviar al técnico» no tiene por dónde mandarle la visita.',
            action: linked ? 'Que mande un mensaje al WhatsApp de la empresa y vuelve a intentar.' : 'Edita su usuario y elige su contacto.',
            where: USERS)
  end

  # ---- la visita ----
  def visit_findings
    visits = @order.case_meetings.order(:starts_at)
    upcoming = visits.active.where(ends_at: Time.current..).first
    return [scheduled_finding(upcoming), site_finding] if upcoming

    last = visits.last
    title = last ? "No tiene visita próxima: la última fue el #{at(last.starts_at)}#{' y se canceló' if last.cancelled?}" : 'No tiene visita agendada'
    [finding('no_visit', 'fail', "#{title}. Por eso no sale en «Mis visitas»", action: 'Agéndala con día y hora.', where: 'Agendar visitas')]
  end

  def scheduled_finding(visit)
    other = visit.organizer_id.present? && @order.assignee_id.present? && visit.organizer_id != @order.assignee_id
    finding('scheduled', 'ok', "La visita es el #{at(visit.starts_at)}",
            detail: ["«#{VISITS}» enseña un día a la vez: sale al abrir ese día.", (if other
                                                                                      "La agenda de Google es la de #{visit.organizer&.name}."
                                                                                    end)]
                      .compact.join(' '))
  end

  def site_finding
    return if @order.on_site_effective

    finding('not_on_site', 'fail', 'La orden está marcada como trabajo que no es en campo: por eso no sale en «Mis visitas»',
            action: 'Márcala «En campo» en la orden, o en su tipo de caso para las siguientes.', where: where)
  end

  def finish_finding
    missing = @order.service_report_missing
    return if missing.empty?

    labels = I18n.with_locale(:es) { missing.map { |key| I18n.t("service_reports.missing.#{key}") }.to_sentence }
    finding('cannot_finish', 'warn', "Para terminarla falta #{labels}", detail: 'Mientras falte, el sistema no deja darla por terminada.',
                                                                        where: where)
  end

  # ---- un técnico ----
  def report_person(user)
    route = ::Field::Route.new(Access::Grant.for(@account.account_users.find_by(user_id: user.id)).case_tickets(@account.case_tickets), user, today,
                               @zone)
    count = route.visits.size
    contact = @account.account_users.find_by(user_id: user.id)&.agent_contact
    report("Las visitas de #{user.name}",
           [finding('person_today', 'ok', count.zero? ? 'Hoy no tiene visitas' : "Hoy tiene #{count} visitas en «#{VISITS}»",
                    detail: '«Mis visitas» enseña un día a la vez.', action: 'Si falta una, dime el folio de la orden y la reviso.'),
            (contact_finding(user) if contact.nil? || !@account.conversations.exists?(contact_id: contact.id))])
  end
end

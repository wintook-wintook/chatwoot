# frozen_string_literal: true

# ================================================================================
# @tickets_cases — conversaciones de un caso
# ================================================================================
# POST /api/v1/accounts/:id/case_tickets/:case_ticket_id/conversation
#        { conversation_id }  → liga una conversación del contacto (display_id)
#        { inbox_id }         → usa la conversación abierta del contacto en esa
#                               bandeja o crea una nueva ahí
# GET    …/case_tickets/:case_ticket_id/conversations      → ligadas y sin ligar
# DELETE …/case_tickets/:case_ticket_id/conversations/:id  → la desliga: una adicional se quita; la principal se suelta
#                                                            y sube la adicional más antigua (o el caso queda sin
#                                                            principal, como al moverla). → { promoted_display_id }
# GET    …/conversations/move_targets                       → casos del mismo contacto (no cerrados)
# POST   …/conversations/:id/move { target_case_id }        → la pasa a otro caso (principal o adicional)
# POST   …/conversations/:id/primary                        → la adicional pasa a principal
#
# La primera que se liga es la PRINCIPAL (case_tickets.conversation_id): es a la
# que se responde y la que reabre el caso; solo cambia a mano («Hacer principal») o
# al moverla a otro caso (sube la adicional más antigua, o el caso queda sin). Plan Actividad del
# caso — las siguientes quedan como ADICIONALES (p. ej. el hilo de correo): solo
# se leen para la actividad del caso.
# Una conversación no puede ser principal de dos casos abiertos de la misma clase
# (los agentes IA y el orquestador buscan el caso por conversación y clase).
# ================================================================================

class Api::V1::Accounts::CaseConversationsController < Api::V1::Accounts::BaseController
  include CaseConversationMoves # «Mover a otro caso…» y «Hacer principal»

  REUSABLE_STATUSES = %w[open pending].freeze

  before_action :set_ticket
  before_action :check_editable, only: %i[create destroy]

  def index
    linked = @ticket.linked_conversations
    others = @ticket.contact ? contact_conversations.where.not(id: linked.map(&:id)).order(last_activity_at: :desc) : []
    render json: { conversations: linked.map { |c| conversation_json(c) }, unlinked: others.map { |c| conversation_json(c) } }
  end

  def create
    conversation, created = params[:conversation_id].present? ? existing_conversation : inbox_conversation
    return if performed?

    if @ticket.conversation_id
      link_extra!(conversation, created)
    else
      return if clashing_case?(conversation)

      link!(conversation, created)
    end
    render json: { conversation_display_id: conversation.display_id, inbox_id: conversation.inbox_id, created: created,
                   primary: @ticket.conversation_id == conversation.id },
           status: :created
  rescue ActiveRecord::RecordInvalid => e
    render_error(e.record.errors.full_messages.to_sentence)
  end

  def destroy
    conversation = linked_conversation
    return render_error('Esa conversación no está ligada a este caso') unless conversation

    promoted = ActiveRecord::Base.transaction { unlink!(conversation) }
    render json: { promoted_display_id: promoted&.display_id }
  rescue ActiveRecord::RecordInvalid => e
    render_error(e.record.errors.full_messages.to_sentence)
  end

  def move_targets
    cases = account_case_tickets.where(contact_id: @ticket.contact_id).where.not(id: @ticket.id)
                                .where.not(status: %w[closed cancelled]).includes(:case_type)
                                .order(updated_at: :desc).limit(50)
    cases = cases.none unless @ticket.contact_id
    render json: { cases: cases.map { |c| target_json(c) } }
  end

  private

  def target_json(ticket)
    { id: ticket.id, folio: ticket.folio, title: ticket.title, status: ticket.status,
      case_type_name: ticket.case_type&.name, has_primary: ticket.conversation_id.present? }
  end

  def set_ticket
    @ticket = account_case_tickets.find(params[:case_ticket_id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'Caso no encontrado' }, status: :not_found
  end

  def check_editable
    return render_error('Asigna un contacto al caso para ligar una conversación') unless @ticket.contact

    render_error('El caso está cerrado') if @ticket.frozen_for_edit?
  end

  def contact_conversations
    @ticket.contact.conversations.where(account_id: Current.account.id).includes(:inbox)
  end

  def existing_conversation
    conversation = contact_conversations.find_by(display_id: params[:conversation_id])
    return render_error('Esa conversación no es del contacto del caso') unless conversation

    [conversation, false]
  end

  def inbox_conversation
    inbox = Current.user.assigned_inboxes.find_by(id: params[:inbox_id])
    return render_error('Elige una bandeja') unless inbox

    reusable = contact_conversations.where(inbox_id: inbox.id, status: REUSABLE_STATUSES)
                                    .order(last_activity_at: :desc).first
    return [reusable, false] if reusable

    [new_conversation(inbox), true]
  end

  def new_conversation(inbox)
    contact_inbox = ContactInboxBuilder.new(contact: @ticket.contact, inbox: inbox).perform
    ConversationBuilder.new(params: ActionController::Parameters.new({}), contact_inbox: contact_inbox).perform
  rescue ActionController::ParameterMissing
    render_error('Al contacto le falta el teléfono o el correo que pide esa bandeja')
  rescue StandardError
    render_error('No se puede crear una conversación en esa bandeja')
  end

  # Otro caso abierto de la misma clase que ya la tiene como principal (sin contar `except`).
  def clashing_ticket(conversation, ticket, except: nil)
    klass = ticket.case_type&.case_class || 'support'
    Current.account.case_tickets.of_class(klass).where(conversation_id: conversation.id)
           .where.not(status: CaseTicket::CLOSED_STATUSES).where.not(id: [ticket.id, except&.id].compact).first
  end

  def clashing_case?(conversation, ticket = @ticket, except: nil)
    other = clashing_ticket(conversation, ticket, except: except)
    return false unless other

    render_error("Esa conversación ya tiene el caso #{other.folio} abierto")
    true
  end

  def link!(conversation, created)
    @ticket.update!(conversation: conversation)
    @ticket.extra_conversation_links.where(conversation: conversation).destroy_all
    log!(:conversation_link, conversation, created: created)
  end

  def link_extra!(conversation, created)
    @ticket.extra_conversation_links.create!(account: Current.account, conversation: conversation, linked_by: current_user)
    log!(:conversation_link, conversation, created: created, extra: true)
  end

  def log!(type, conversation, ticket: @ticket, **extra)
    ticket.case_events.create!(
      account: Current.account, event_type: type, origin: :agent, actor: current_user,
      payload: { display_id: conversation.display_id, inbox_name: conversation.inbox&.name }.merge(extra)
    )
  end

  def conversation_json(conversation)
    { display_id: conversation.display_id, primary: conversation.id == @ticket.conversation_id,
      inbox_id: conversation.inbox_id, inbox_name: conversation.inbox&.name,
      channel_type: conversation.inbox&.channel_type, status: conversation.status,
      last_activity_at: conversation.last_activity_at }
  end

  def render_error(message)
    render json: { error: message }, status: :unprocessable_entity
  end
end

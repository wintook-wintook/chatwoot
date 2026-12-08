# frozen_string_literal: true

# Conversaciones de un caso — «Mover a otro caso…» (la principal o una adicional) y
# «Hacer principal» (una adicional). Va en CaseConversationsController; usa de ahí
# @ticket, clashing_case?/clashing_ticket, log! y render_error.
module CaseConversationMoves
  extend ActiveSupport::Concern

  included do
    before_action :check_editable, only: %i[move primary]
  end

  # Mueve el vínculo en una sola operación: en el destino queda como principal si no
  # tiene, si no como adicional; si era la principal de este caso, sube la adicional
  # más antigua (que no choque con otro caso abierto) o el caso queda sin principal.
  def move
    conversation = linked_conversation
    return render_error('Esa conversación no está ligada a este caso') unless conversation

    target = move_target(conversation)
    return if performed?

    promoted = nil
    ActiveRecord::Base.transaction do
      promoted = unlink_for_move!(conversation, target)
      attach_to!(target, conversation)
    end
    render json: { target_case_id: target.id, target_folio: target.folio, primary: target.reload.conversation_id == conversation.id,
                   promoted_display_id: promoted&.display_id }
  rescue ActiveRecord::RecordInvalid => e
    render_error(e.record.errors.full_messages.to_sentence)
  end

  # La adicional pasa a principal; la que era principal se queda como adicional.
  def primary
    link = @ticket.extra_conversation_links.joins(:conversation).find_by(conversations: { display_id: params[:id] })
    return render_error('Solo una conversación adicional puede pasar a principal') unless link

    conversation = link.conversation
    return if clashing_case?(conversation)

    previous = @ticket.conversation
    ActiveRecord::Base.transaction do
      link.destroy!
      @ticket.update!(conversation: conversation)
      @ticket.extra_conversation_links.create!(account: Current.account, conversation: previous, linked_by: current_user) if previous
      log!(:conversation_link, conversation, primary_changed: true, previous_display_id: previous&.display_id)
    end
    head :ok
  rescue ActiveRecord::RecordInvalid => e
    render_error(e.record.errors.full_messages.to_sentence)
  end

  private

  def linked_conversation
    @ticket.linked_conversations.find { |c| c.display_id.to_s == params[:id].to_s }
  end

  def move_target(conversation)
    target = account_case_tickets.find_by(id: params[:target_case_id])
    error = move_target_error(target, conversation)
    return render_error(error) if error
    # En el destino sin principal queda como principal: misma regla que al ligar.
    return if target.conversation_id.nil? && clashing_case?(conversation, target, except: @ticket)

    target
  end

  def move_target_error(target, conversation)
    return 'Elige el caso al que se mueve' if target.nil? || target.id == @ticket.id
    return 'El otro caso es de otro contacto' unless target.contact_id == @ticket.contact_id
    return "El caso #{target.folio} está cerrado" if target.frozen_for_edit?

    "Esa conversación ya está ligada al caso #{target.folio}" if target.linked_conversations.include?(conversation)
  end

  def unlink_for_move!(conversation, target) = unlink!(conversation, moved_to: target.folio)

  # Suelta la conversación de este caso; si era la principal, sube una adicional (la más antigua que no choque con
  # otro caso abierto) o el caso queda sin principal. «Desligar del caso» y «Mover a otro caso». → la que subió o nil
  def unlink!(conversation, **extra)
    log!(:conversation_unlinked, conversation, **extra)
    if @ticket.conversation_id == conversation.id
      @ticket.update!(conversation: nil)
      return promote_oldest_extra!
    end

    @ticket.extra_conversation_links.find_by!(conversation: conversation).destroy!
    nil
  end

  def promote_oldest_extra!
    @ticket.extra_conversation_links.includes(:conversation).order(:created_at, :id).each do |link|
      next if clashing_ticket(link.conversation, @ticket)

      link.destroy!
      @ticket.update!(conversation: link.conversation)
      log!(:conversation_link, link.conversation, primary_changed: true)
      return link.conversation
    end
    nil
  end

  def attach_to!(target, conversation)
    extra = target.conversation_id.present?
    if extra
      target.extra_conversation_links.create!(account: Current.account, conversation: conversation, linked_by: current_user)
    else
      target.update!(conversation: conversation)
    end
    log!(:conversation_link, conversation, ticket: target, extra: extra, moved_from: @ticket.folio)
  end
end

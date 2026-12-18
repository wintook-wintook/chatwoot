# frozen_string_literal: true

# Campaña con IA · Conseguir prospectos — «Crear la oportunidad» (2026-12-17): al pasar al interesado a una persona o al
# agendar su cita, queda en el embudo con lo que contestó. Si el contacto ya tiene una oportunidad abierta se usa esa (no
# se repite). La recibe, en orden: quien se eligió en la campaña, el responsable fijo del contacto, quien quedó con la
# conversación, el dueño de la campaña.
#   memoria: motor2_state['opportunity_id'] (la cuentan los Resultados)
#
#   TrackingCampaigns::LeadOpportunity.new(tracking, conversation, function).call(resumen) → CaseTicket o nil
class TrackingCampaigns::LeadOpportunity
  STATE_KEY = 'opportunity_id'

  # ¿Se usó una que el contacto ya tenía abierta?
  attr_reader :reused

  def initialize(tracking, conversation, function)
    @tracking = tracking
    @conversation = conversation
    @function = function
    @account = tracking.account
  end

  def call(summary)
    return unless @function.lead_opportunity? && @conversation && case_type
    return if state[STATE_KEY].present?

    ticket = open_one
    @reused = ticket.present?
    ticket ? link(ticket) : ticket = create(summary)
    @tracking.reload.update_columns(motor2_state: state.merge(STATE_KEY => ticket.id), updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    ticket
  end

  # El tipo elegido o, si ya no existe, el primero comercial de la cuenta.
  def self.case_type(account, id)
    types = TrackingCampaigns::LeadOptions.types(account)
    (id.present? && types.find_by(id: id)) || types.first
  end

  def self.answers_text(answers)
    answers.to_h.reject { |_, answer| answer == Motor2::Skills::Lead::NO_ANSWER }.map { |question, answer| "• #{question} #{answer}" }.join("\n")
  end

  private

  def state = @tracking.motor2_state.to_h

  def case_type = @case_type ||= self.class.case_type(@account, @function.lead['case_type_id'])

  def contact = @conversation.contact

  def open_one
    @account.case_tickets.commercial.where(contact_id: contact.id, status: CaseTicket::PENDING_STATUSES).order(created_at: :desc).first
  end

  # La plática de la campaña queda ligada a la oportunidad que ya tenía.
  def link(ticket)
    return if ticket.conversation_id == @conversation.id
    return ticket.update!(conversation: @conversation) if ticket.conversation_id.nil?

    ticket.extra_conversation_links.find_or_create_by!(account: @account, conversation: @conversation)
  end

  def create(summary)
    campaign = @tracking.tracking_campaign
    answers = self.class.answers_text(state['answers']) if summary.to_s.exclude?('•') # al pasarlo, el resumen ya las trae
    detail = [("Campaña: #{campaign.name}" if campaign), summary, answers].compact_blank.join("\n")
    Cases::OrchestratorService.new(account: @account, contact: contact, conversation: @conversation)
                              .create_for_manual(title: "Prospecto: #{contact.name}".first(255), description: detail,
                                                 case_type_id: case_type.id, assignee_id: assignee_id)
  end

  def assignee_id
    @function.lead['user_id'] || contact.effective_owner_id || @conversation.reload.assignee_id || @tracking.tracking_campaign&.user_id
  end
end

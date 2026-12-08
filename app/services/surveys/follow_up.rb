# frozen_string_literal: true

# Plan-Encuestas — cerrar el ciclo después de una respuesta:
#   · baja → caso de recuperación (si la encuesta tiene tipo de caso) para quien toca, con fecha límite (de fábrica 48 h)
#     y la respuesta en la descripción; queda ligado (recovery_case_id). Sin tipo de caso, solo una nota en el cliente.
#   · promotor (NPS 9–10 o satisfacción 5) → le pide reseña (liga de Google) y/o un referido (/opinion/r/:token).
#   · una nota en el caso de donde salió, para que se vea en su actividad.
#
#   Surveys::FollowUp.new(response).call
class Surveys::FollowUp
  def initialize(response)
    @response = response
    @survey = response.survey
    @account = response.account
  end

  def call
    return unless @survey

    note_origin
    recover if @response.low? && @response.recovery_case_id.nil?
    thank_promoter if promoter?
  end

  private

  def low_rule = @survey.setting(:low).to_h

  def recover
    type_id = low_rule['case_type_id']
    return unless type_id && @response.contact

    ticket = Cases::OrchestratorService.new(account: @account, contact: @response.contact)
                                       .create_for_manual(title: title, description: summary, case_type_id: type_id,
                                                          priority: 'high', assignee_id: assignee&.id)
    ticket.update_columns(due_at: low_rule['hours'].to_i.hours.from_now) if ticket.respond_to?(:due_at) # rubocop:disable Rails/SkipsModelValidations
    @response.update!(recovery_case_id: ticket.id)
  rescue StandardError => e
    Rails.logger.error("[Surveys::FollowUp] caso de recuperación de la respuesta #{@response.id}: #{e.message}")
  end

  def title = "Recuperar a #{@response.contact&.name}: #{@survey.name} con calificación baja".first(200)

  def summary
    lines = @response.answers.values.map { |a| "• #{a['text']} → #{Surveys::Format.value(a)}" }
    origin = @response.case_ticket ? "\nSalió del caso #{@response.case_ticket.try(:folio) || @response.case_ticket_id}." : ''
    "#{lines.join("\n")}#{origin}"
  end

  def assignee
    case low_rule['assignee']
    when 'user' then @account.users.find_by(id: low_rule['user_id'])
    when 'owner' then owner
    else @response.evaluated_user || owner
    end
  end

  def owner
    id = @response.contact.try(:owner_id)
    id && @account.users.find_by(id: id)
  end

  def note_origin
    ticket = @response.case_ticket
    return unless ticket

    ticket.case_events.create!(account: @account, event_type: :internal_note, origin: :system,
                               payload: { field: 'survey', content: "El cliente contestó «#{@survey.name}»:\n#{summary}" })
  rescue StandardError => e
    Rails.logger.warn("[Surveys::FollowUp] nota del caso: #{e.message}")
  end

  def promoter? = @response.promoter? || (@response.nps.nil? && @response.csat.to_i == 5)

  def thank_promoter
    rule = @survey.setting(:promoter).to_h
    parts = []
    parts << I18n.t('surveys.promoter.review', url: rule['review_url']) if rule['review_url']
    parts << I18n.t('surveys.promoter.referral', url: referral_url) if rule['referral'] && @response.contact
    return if parts.empty?

    text = [I18n.t('surveys.promoter.thanks', name: first_name), *parts].join("\n\n")
    Surveys::Delivery.new(@account, @response.contact).deliver(text, subject: I18n.t('surveys.promoter.subject'))
  end

  def first_name = @response.contact&.name.to_s.split.first.to_s

  def referral_url = "#{ENV.fetch('FRONTEND_URL', '')}/opinion/r/#{Surveys::Referral.token(@response)}"
end

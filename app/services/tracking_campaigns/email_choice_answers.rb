# frozen_string_literal: true

# Campaña con IA — Generar citas por correo: lo que pasa cuando el cliente contesta con los botones del correo
# (TrackingCampaigns::EmailChoices), en la página (Public::CampaignChoicesController) o al reservar (Public::BookingsController):
#   doubts!  «Tengo dudas»: nota con su duda y su WhatsApp, a una persona (escalamiento de la bandeja); la campaña se pausa
#   no!      «No me interesa»: por ahora no (solo deja esta campaña) o la baja de todo
#   booked!  reservó en la página: la cita de la campaña (CampaignSellerOutcomes#booked)
module TrackingCampaigns::EmailChoiceAnswers
  module_function

  # «Tengo dudas»: a una persona, con su duda y su WhatsApp (si los dejó). La campaña ya no le escribe.
  def doubts!(tracking, phone: nil, question: nil)
    phone = save_phone(tracking.contact, phone)
    conversation = tracking.conversation
    lines = ['Tiene dudas (botón del correo): quiere que lo contacten.']
    lines << "WhatsApp: #{phone}" if phone
    lines << "Su duda: #{question.to_s.strip.first(TrackingCampaigns::EmailChoices::MAX_QUESTION)}" if question.present?
    note(tracking, conversation, lines.join("\n"))
    if conversation
      Motor2::HandoffAssign.call(conversation, doubts_target(tracking), tracking: tracking)
      Motor2::AttendClock.start(tracking, conversation)
    end
    TrackingCampaigns::EmailChoices.mark!(tracking, 'doubts')
    tracking.update_columns(outcome: 'handed_off', updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    tracking.pause! unless tracking.paused?
    after_doubts(tracking)
  end

  DOUBTS_NOTE = 'Pidió con el botón del correo que lo contacte una persona del equipo y ya se le avisó; si pregunta, dile que ' \
                'pronto lo contactan.'

  # Generar citas: si mientras tanto escribe, la IA le contesta sus dudas (Motor2::AfterGoal, 2026-12-18).
  def after_doubts(tracking)
    return unless Motor2::AfterGoal.booking_kind?(tracking)

    Motor2::AfterGoal.mark!(tracking.reload, note: DOUBTS_NOTE)
  end

  # A quién: la persona o equipo de los botones; si no, el de «a quién lo pasa» de la campaña; si no, su dueño.
  def doubts_target(tracking)
    choices = TrackingCampaigns::EmailChoices.settings(tracking.tracking_campaign)
    brief = tracking.tracking_campaign.brief.to_h
    if choices['user_id'] || choices['team_id']
      { user_id: choices['user_id'], team_id: choices['team_id'] }
    else
      { user_id: brief['relay_user_id'], team_id: brief['relay_team_id'] }
    end
  end

  # «No me interesa»: not_now → solo deja esta campaña (future_yes: puede entrar en otras); unsubscribe → la baja de todo.
  NO_ANSWERS = { 'not_now' => ['future_yes', 'Por ahora no, en otra ocasión sí (botón del correo)'],
                 'unsubscribe' => ['unsubscribe', 'No quiere recibir más correos (botón del correo)'] }.freeze

  def no!(tracking, kind)
    kind = 'not_now' unless NO_ANSWERS.key?(kind)
    outcome, reason = NO_ANSWERS.fetch(kind)
    outcomes(tracking)&.apply(outcome, reason)
    TrackingCampaigns::EmailChoices.mark!(tracking.reload, kind)
  end

  def outcomes(tracking)
    function = Motor2::Config.for(tracking)&.function
    function.respond_to?(:outcomes) ? function.outcomes(tracking, tracking.conversation) : nil
  end

  # Reservó en la página después de dar clic en «Agendar mi cita»: cuenta como la cita de la campaña.
  def booked!(tracking, meeting)
    outcomes(tracking)&.booked(meeting)
    tracking.update_columns(booked_at: Time.current) if tracking.reload.booked_at.nil? # rubocop:disable Rails/SkipsModelValidations
    TrackingCampaigns::EmailChoices.mark!(tracking.reload, 'booked')
  rescue StandardError => e
    Rails.logger.error("[EmailChoices] cita #{tracking.id}: #{e.class}: #{e.message}")
  end

  def note(tracking, conversation, text)
    return unless conversation

    Motor2::Delivery.note(tracking, conversation, "📧 #{tracking.tracking_campaign&.name}: #{text}")
  end

  # Su WhatsApp, si lo dejó y el contacto no tenía (o no lo tiene otro contacto). Devuelve el número normalizado.
  def save_phone(contact, raw)
    number = normalize_phone(raw)
    return nil unless number && contact

    taken = contact.account.contacts.where(phone_number: number).where.not(id: contact.id).exists?
    contact.update(phone_number: number) if contact.phone_number.blank? && !taken
    number
  end

  # 10 dígitos = México (+52); con lada de país se respeta (igual que Surveys::PublicContact).
  def normalize_phone(text)
    digits = text.to_s.gsub(/\D/, '')
    return if digits.length < 10

    number = digits.length == 10 && !text.to_s.strip.start_with?('+') ? "+52#{digits}" : "+#{digits}"
    number if number.match?(/\A\+[1-9]\d{9,14}\z/)
  end
end

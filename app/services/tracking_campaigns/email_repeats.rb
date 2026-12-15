# frozen_string_literal: true

# Campaña por correo · Ofrecer — la casilla «Repetir el correo anterior» de un recordatorio (2026-12-14):
#   touches['emails'][n] = { 'repeat' => true, 'subject' => 'otro asunto' (opcional), …lo que tenía escrito }
# No es una copia: al mandarlo se toma el correo anterior (texto, imágenes y adjuntos), así que cambiar el original cambia
# los repetidos. Marcada en todos, sale siempre el primero. Lo que tenía escrito se queda guardado por si la quitan.
# Si el anterior lo escribió la IA, sale el mismo texto que le llegó a ese contacto (motor2_state['ai_email']).
module TrackingCampaigns::EmailRepeats
  KINDS = %w[offer appointments].freeze
  STATE_KEY = 'ai_email'

  module_function

  # Lo que se guarda de la casilla.
  def clean(raw)
    { 'repeat' => (true if ActiveModel::Type::Boolean.new.cast(raw['repeat'])),
      'subject' => raw['subject'].to_s.squish.first(TrackingCampaigns::EmailSubject::MAX_LENGTH).presence }
  end

  # ¿El correo de esa posición (0, 1…) repite el anterior? El primero nunca.
  def repeat?(campaign, emails, index)
    index.positive? && emails[index].to_h['repeat'].present? && KINDS.include?(campaign.brief.to_h['kind'])
  end

  # La posición del correo que sale de verdad: el primero hacia atrás que no repite.
  def source(campaign, emails, index)
    index -= 1 while repeat?(campaign, emails, index)
    index
  end

  def emails(campaign) = Array(campaign.touches.to_h['emails'])

  def repeated?(campaign, number) = repeat?(campaign, emails(campaign), number.to_i - 1)

  # ¿La IA no tiene que escribir el correo n? (lo escribió la empresa o repite el anterior; Motor2Check)
  def ready?(campaign, number) = repeated?(campaign, number) || TrackingCampaigns::Motor2Brief.email_body(campaign, number).present?

  # El asunto propio del correo n, ya con los datos del contacto (nil: el de la campaña). Repetir uno con otro asunto
  # también repite ese asunto.
  def subject(campaign, number, contact)
    list = emails(campaign)
    index = number.to_i - 1
    while repeat?(campaign, list, index)
      own = list[index]['subject']
      return TrackingCampaigns::EmailSubject.render(own, contact, campaign) if own.present?

      index -= 1
    end
  end

  # El del correo que está por salir en esa conversación (Messages::MessageBuilder).
  def subject_for(conversation)
    tracking = ContactTracking.where(conversation_id: conversation.id).where.not(tracking_campaign_id: nil).order(:id).last
    return unless tracking&.tracking_campaign&.motor2? && tracking.inbox&.email? && tracking.motor2_state.to_h['follow_up'].blank?

    subject(tracking.tracking_campaign, tracking.attempt_count + 1, tracking.contact)
  end

  # El anterior lo escribió la IA: se guarda al mandarlo (solo si el que sigue lo repite)…
  def remember(tracking, text)
    return text unless text.present? && repeated?(tracking.tracking_campaign, tracking.attempt_count + 2)

    tracking.update_columns(motor2_state: tracking.motor2_state.to_h.merge(STATE_KEY => text)) # rubocop:disable Rails/SkipsModelValidations
    text
  end

  # …y aquí se vuelve a usar, tal cual.
  def remembered(tracking)
    tracking.motor2_state.to_h[STATE_KEY].presence if repeated?(tracking.tracking_campaign, tracking.attempt_count + 1)
  end
end

# frozen_string_literal: true

# Campaña con IA — la parte de la revisión antes de lanzar (Motor2Check) que mira las plantillas de WhatsApp: a quien no
# ha escrito solo se le puede escribir con plantilla aprobada, en la apertura y en cada toque; si dos usan la misma, le
# llegaría lo mismo dos veces.
class TrackingCampaigns::Motor2TouchCheck
  def initialize(campaign, attempts)
    @campaign = campaign
    @templates = Array(campaign.touches.to_h['templates'])
    @attempts = attempts
    @repeats = TrackingCampaigns::CommunicateRepeats.applies?(campaign)
  end

  def call
    approved = approved_templates
    (1..@attempts).map do |n|
      name = template_for(n)
      label = label_for(n)
      next item(n, 'error', "#{label}: elige su plantilla de WhatsApp.") unless name
      next item(n, 'error', "#{label}: la plantilla «#{name}» no está aprobada o ya no existe.") unless approved.include?(name)
      next item(n, 'warning', "#{label}: usa la misma plantilla que «#{repeated_of(n)}»; le llegaría lo mismo.") if !@repeats && repeated_of(n)
      next item(n, 'warning', "#{label}: la plantilla «#{name}» parece #{other_use(name)}, no de un aviso. Lee cómo llega.") if other_use(name)

      item(n, 'ok', "#{label}: plantilla «#{name}».")
    end
  end

  # El mensaje 1 es la apertura; los demás, los toques a quien no contesta.
  def self.label(number, repeats: false)
    return 'Primer mensaje' if number == 1

    "#{repeats ? 'Repetición' : 'Recordatorio'} #{number - 1}"
  end

  private

  # Comunicar: son repeticiones del mismo mensaje; sin plantilla propia usan la del primero (CommunicateRepeats).
  def template_for(number) = @templates[number - 1].presence || (@templates.first.presence if @repeats)

  def label_for(number) = self.class.label(number, repeats: @repeats)

  # Comunicar con la plantilla de otra cosa: «Te invitamos a Felicitación de Navidad el tu empresa» (2026-12-14).
  OTHER_USES = { 'de una invitación a un evento' => /te\s+invitamos|te\s+esperamos/i,
                 'de una promoción' => /precio\s+especial|promoci[oó]n|descuento/i,
                 'de una encuesta' => /encuesta|preguntas\s+sobre/i, 'de un cobro o vencimiento' => /\bvence\b|\bpago\s+pendiente/i,
                 'de seguimiento' => /[uú]ltimo\s+mensaje|pudiste\s+ver|hace\s+tiempo\s+que/i }.freeze

  def other_use(name)
    return unless @repeats

    body = Array(template(name)['components']).find { |c| c['type'] == 'BODY' }.to_h['text'].to_s
    OTHER_USES.find { |_, pattern| body.match?(pattern) }&.first
  end

  def template(name) = Array(@campaign.inbox.channel.try(:message_templates)).find { |t| t['name'] == name }.to_h

  # El mensaje anterior que ya usa esa plantilla, o nil.
  def repeated_of(number)
    first = @templates.first(number - 1).index(@templates[number - 1])
    first && self.class.label(first + 1)
  end

  def approved_templates
    Array(@campaign.inbox.channel.try(:message_templates)).select { |t| t['status'].to_s.casecmp('approved').zero? }.pluck('name')
  end

  def item(number, level, text) = { key: :"touch_#{number}", level: level, text: text }
end

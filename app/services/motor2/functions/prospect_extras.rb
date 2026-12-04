# frozen_string_literal: true

# «Atención a prospectos» — lo que pasa alrededor de la plática (lo incluye Motor2::Functions::Prospects):
#   lo que comparten los tres agentes (seguimiento, recordatorio de cita, plazo, cotizar): Motor2::Functions::Extras
#   ad_block             de qué anuncio de clic a WhatsApp viene (para el prompt)
#   equipment_block      con taller (Plan-Servicio-Taller-Equipos T7): qué datos pedir del equipo según su tipo
module Motor2::Functions::ProspectExtras
  include Motor2::Functions::Extras

  private

  # Los tipos de equipo de la cuenta (Catálogos › Tipos de equipo): si busca servicio para un equipo, sus datos.
  def equipment_block
    types = EquipmentType.active.ordered.where(account_id: config.account.id).limit(6).to_a
    return '' if types.empty?

    lines = types.map do |type|
      data = [type.identifier_label, 'marca', 'modelo', *type.fields.pluck('label').first(3), type.meter_unit].compact
      "- #{type.name}: #{data.join(', ')}"
    end
    'EQUIPOS QUE RECIBIMOS: si quiere servicio para un equipo, pregunta qué equipo es y, de uno en uno y sin ' \
      "interrogarlo, sus datos (guárdalos con guardar_respuesta o en la nota de la cita):\n#{lines.join("\n")}"
  end

  # Viene de un anuncio de clic a WhatsApp (Whatsapp::IncomingMessageBaseService#note_ad_referral): de cuál.
  def ad_block(conversation)
    ad = conversation.try(:additional_attributes).to_h['ad_referral'].to_h
    text = [ad['headline'], ad['body']].compact_blank.join(' — ')
    return '' if text.blank?

    "VIENE DEL ANUNCIO: «#{text.first(300)}». Si su primer mensaje es genérico («info», «precio»), dale la bienvenida " \
      'hablando de eso (sin preguntarle qué le interesó) y sigue con tus preguntas.'
  end
end

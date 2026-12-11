# frozen_string_literal: true

# Campaña con IA · Comunicar — las repeticiones programadas: el mismo mensaje vuelve a salir en las fechas que puso la
# empresa (no «si no contesta»). Cada una sale con su plantilla (Motor2::CampaignSendHook) y se detienen solo cuando
# acusa recibo (con «Pedir acuse de recibido») o pide que ya no le escriban; contestar no las detiene (Motor2::Reply).
#
#   brief['repeats'] = [{ 'at' => '2026-12-14T15:00:00Z' }, …]   el momento exacto (la pantalla manda la hora local del
#                                                                navegador ya con su zona), hasta MAX, en orden
#
# Al inscribir a cada contacto (TrackingCampaigns::TrackingBuilder) quedan en motor2_state['schedule'], como las fechas
# de Recordar (ContactTrackings::DueSchedule). Las que ya pasaron cuando entra no salen.
module TrackingCampaigns::CommunicateRepeats
  MAX = 4
  ZONE = 'America/Mexico_City'
  # Una repetición pegada a la anterior no sale (el horario de la bandeja pudo mover el primer mensaje).
  GAP = 1.hour

  module_function

  def sanitize(raw)
    Array(raw).first(MAX * 2).filter_map { |row| clean_at(row.respond_to?(:to_unsafe_h) ? row.to_unsafe_h : row.to_h) }
              .uniq.sort.first(MAX).map { |at| { 'at' => at } }
  end

  # Sin zona («2026-12-14T09:00») se toma como hora de México.
  def clean_at(row)
    text = row['at'].to_s.strip
    return unless text.match?(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/)

    Time.find_zone(ZONE).parse(text)&.utc&.iso8601
  rescue ArgumentError
    nil
  end

  def applies?(campaign) = campaign.present? && campaign.brief.to_h['kind'] == 'communicate'

  def times(campaign)
    Array(campaign.brief.to_h['repeats']).filter_map { |row| Time.zone.parse(row['at'].to_s) }
  end

  # El correo de esa posición; en Comunicar, una repetición sin texto propio es el mismo mensaje (no uno de la IA).
  def email(campaign, emails, index)
    own = emails[index].to_h
    own['body'].blank? && applies?(campaign) ? emails.first.to_h : own
  end

  # Revisar y lanzar (TrackingCampaigns::Motor2Check): [nivel, texto] o nil sin repeticiones.
  def check(campaign)
    all = times(campaign)
    return nil if all.empty?

    start = [campaign.scheduled_for, Time.current].compact.max
    late = all.count { |at| at <= start + GAP }
    if late.positive?
      return ['warning', "#{late} repetición(es) caen antes o muy cerca del primer mensaje y no van a salir: cámbialas en «Mensajes»."]
    end

    days = all.map { |at| at.in_time_zone(local_zone(campaign)).strftime('%d/%m %H:%M') }.join(', ')
    ['ok', "Se repite #{all.size} vez(ces): #{days}. Se detiene con el acuse de recibido o si pide que ya no le escriban."]
  end

  # Para decir las horas: la de la bandeja (si es UTC, la de México).
  def local_zone(campaign)
    zone = Time.find_zone(campaign.inbox&.timezone.presence || ZONE)
    zone.nil? || zone.name == 'UTC' ? Time.find_zone(ZONE) : zone
  end

  # Lo que lleva el seguimiento de un contacto: cuántos mensajes, la plantilla de cada uno y las fechas que siguen.
  # touches: lo de TrackingCampaigns::Motor2Brief.tracking_touches (max_attempts y whatsapp_templates del primero y
  # de cada repetición, en orden).
  def tracking_attributes(campaign, first_at, touches)
    all = times(campaign)
    kept = all.each_index.select { |i| all[i] > (first_at || Time.current) + GAP }
    templates = Array(touches[:whatsapp_templates])
    { max_attempts: 1 + kept.size,
      whatsapp_templates: templates.empty? ? [] : [templates[0], *kept.map { |i| templates[i + 1].presence || templates[0] }],
      motor2_state: { 'schedule' => kept.map { |i| all[i].iso8601 } } }
  end
end

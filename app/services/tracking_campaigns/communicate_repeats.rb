# frozen_string_literal: true

# Campaña con IA · Comunicar — las repeticiones programadas: el mismo mensaje vuelve a salir en las fechas que puso la
# empresa. Cada una sale con su plantilla (Motor2::CampaignSendHook). A quién le llegan (brief['repeat_to']):
#   unseen  (de entrada) solo a quien no lo ha visto: palomitas azules, contestó o dio clic en una liga (Motor2Results#seen?)
#   all     a todos, en cada fecha, aunque contesten
# Lo decide TrackingCampaigns::SendGate justo antes de mandar cada una. La baja las detiene siempre.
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

  # Lo que guarda la campaña.
  def brief(raw)
    repeats = sanitize(raw['repeats'])
    { 'repeats' => repeats.presence, 'repeat_to' => (raw['repeat_to'] == 'all' ? 'all' : 'unseen'),
      'not_found' => raw['not_found'].to_s.presence_in(Motor2::Functions::CampaignCommunicate::NOT_FOUND) || 'handoff' }.compact
  end

  # ¿Ya no le toca esta repetición? Ya le salió el mensaje y lo vio (salvo «A todos»).
  def skip?(tracking)
    campaign = tracking.tracking_campaign
    applies?(campaign) && tracking.attempt_count.to_i.positive? && campaign.brief['repeat_to'] != 'all' &&
      TrackingCampaigns::Motor2Results.new(campaign).seen?(tracking)
  end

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

  # El correo de esa posición; en Comunicar, una repetición sin texto propio es el mismo mensaje (no uno de la IA). En
  # Ofrecer, el que repite el anterior (TrackingCampaigns::EmailRepeats) es ese otro.
  def email(campaign, emails, index)
    own = emails[TrackingCampaigns::EmailRepeats.source(campaign, emails, index)].to_h
    own['body'].blank? && applies?(campaign) ? emails.first.to_h : own
  end

  # Revisar y lanzar (TrackingCampaigns::Motor2Check): [nivel, texto] o nil sin repeticiones.
  def check(campaign)
    all = times(campaign)
    return nil if all.empty?

    start = first_time(campaign)
    late = all.count { |at| at <= start + GAP }
    if late.positive?
      return ['warning', "#{late} repetición(es) caen antes o muy cerca del primer mensaje y no van a salir: cámbialas en «Mensajes»."]
    end

    outside = moved(campaign, all)
    if outside.present?
      return ['warning', "Repeticiones fuera de horario: #{outside}. Para que salgan a esa hora, quita «Solo en horario de atención»."]
    end

    days = all.map { |at| day(campaign, at) }.join(', ')
    who = campaign.brief['repeat_to'] == 'all' ? 'a todos' : 'solo a quien no lo haya visto'
    ['ok', "Se repite #{all.size} vez(ces), #{who}: #{days}."]
  end

  # Cuándo sale de verdad el primer mensaje (fuera de horario, al abrir).
  def first_time(campaign)
    start = [campaign.scheduled_for, Time.current].compact.max
    TrackingCampaigns::Schedule.new(campaign).motor2_time(start) || start
  end

  # Las que caen fuera de horario: a qué hora salen de verdad.
  def moved(campaign, all)
    schedule = TrackingCampaigns::Schedule.new(campaign)
    late = all.filter_map { |at| [at, schedule.motor2_time(at)] if schedule.motor2_time(at).to_i > at.to_i + 60 }
    late.map { |at, real| "la del #{day(campaign, at)} sale el #{day(campaign, real)}" }.join('; ')
  end

  def day(campaign, time) = TrackingCampaigns::Zone.say(campaign.inbox, time)

  # «Prueba real»: salen cada pocos minutos (sin sus fechas); la que no tiene plantilla propia, con la del primer mensaje.
  def test_touches(touches)
    templates = Array(touches[:whatsapp_templates])
    return touches if templates.empty?

    touches.merge(whatsapp_templates: Array.new(touches[:max_attempts]) { |i| templates[i].presence || templates[0] })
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

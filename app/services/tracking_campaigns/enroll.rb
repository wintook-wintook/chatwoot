# frozen_string_literal: true

# ================================================================================
# proyecto@automatizacion_campanas — INSCRIBIR A UN CONTACTO EN UNA CAMPAÑA
# ================================================================================
# Plan: docs/automatizacion_campanas_plan.md (§4.1). El único camino para meter a alguien
# en una campaña: lo usan el lote (BulkAssignService) y la automatización ("Agregar a
# campaña"). Siempre deja una TrackingCampaignEntry, entre o no:
#
#   campaña pausada, terminada o pasado el fin  → omitido "campaign_closed"
#   ya inscrito en esta campaña                  → omitido "already_enrolled"
#   llegó al tope del día (daily_cap)            → omitido "daily_cap"
#   ya tiene un Agente IA activo en el inbox     → omitido "active_tracking"
#   el canal no lo puede contactar (sin teléfono → omitido "not_contactable"
#     en WhatsApp, sin correo en Email…)
#   correo mal escrito o dominio que no recibe   → omitido "invalid_email" (prospeccion V7a)
#   es de una organización de uso interno        → omitido "internal_use" (tus empleados, 2026-12-01)
#   la hora calculada cae después del fin        → omitido "outside_window"
#   si no                                        → inscrito + ContactTracking programado
#
# Dos inscripciones del mismo contacto al mismo tiempo (dos automatizaciones que disparan
# juntas): el índice único deja pasar una; la otra queda "already_enrolled".
#
# CONVERSACIÓN EN VIVO: si la automatización la disparó una conversación del mismo inbox
# de la campaña, el cliente ya está escribiendo y el analizador le contesta por ahí. Un
# primer mensaje proactivo "ya" saldría doble, así que se corre al intervalo de reintento
# de la plantilla —lo mismo que hace la acción vieja "Asignar Agente IA"— y el seguimiento
# usa esa conversación. La ventana se juzga con la hora de la inscripción.
# ================================================================================
class TrackingCampaigns::Enroll
  include ContactTrackings::Eligibility

  # skip_active: false solo lo usa el lote cuando se pide explícitamente por API (la
  # pantalla siempre manda true); la automatización nunca lo desactiva.
  # Los seguimientos de OTRAS campañas 2.0 que sí le escribieron en esos días (del mismo canal, salvo rest_all_channels).
  # También lo usa la revisión antes de lanzar (Motor2Check: cuántos se omiten).
  def self.recent_sends(campaign, days)
    scope = ContactTracking.where(account_id: campaign.account_id)
                           .where.not(tracking_campaign_id: [nil, campaign.id]).where('contact_trackings.last_attempt_at > ?', days.days.ago)
                           .joins(:tracking_campaign).where(tracking_campaigns: { engine: '2', test_of_id: nil })
    return scope if campaign.brief.to_h['rest_all_channels'] || campaign.inbox.nil?

    scope.joins(:inbox).where(inboxes: { channel_type: campaign.inbox.channel_type })
  end

  def initialize(campaign, contact, source:, conversation: nil, automation_rule: nil, agent: nil, # rubocop:disable Metrics/ParameterLists
                 at: Time.current, skip_active: true)
    @campaign = campaign
    @contact = contact
    @source = source
    @conversation = conversation
    @automation_rule = automation_rule
    @agent = agent
    @at = at
    @skip_active = skip_active
  end

  # La TrackingCampaignEntry creada (inscrita u omitida).
  def call
    reason = skip_reason
    return skip(reason) if reason

    send_at = TrackingCampaigns::Schedule.new(@campaign).send_at(@at, day_offset: batch_day_offset)
    return skip('outside_window') unless send_at

    send_at = [send_at, @at + follow_up_delay].max if live_conversation?
    enroll(send_at).tap { |entry| mark_wait(entry, send_at) }
  rescue ActiveRecord::RecordNotUnique
    skip('already_enrolled')
  end

  private

  def skip_reason
    return 'campaign_closed' unless open?
    return 'already_enrolled' if @campaign.entries.enrolled.exists?(contact_id: @contact.id)
    return 'daily_cap' if daily_cap_reached?
    return 'active_tracking' if @skip_active && active_tracking?

    rest_reason || contact_reason
  end

  # prospeccion V4: quien pidió no ser contactado nunca se inscribe, aunque el canal pudiera.
  # prospeccion V7a: correo mal escrito o dominio que no recibe → su propio motivo.
  def contact_reason
    return 'opted_out' if @contact.opted_out?
    return 'internal_use' if @contact.account.internal_contact?(@contact)

    contactable, reason = contactability
    return if contactable

    reason == REASON_INVALID_EMAIL ? 'invalid_email' : 'not_contactable'
  end

  # Cerrada también si le falta el canal o el Agente IA: no hay por dónde ni con qué escribir.
  def open?
    @campaign.accepting_entries?(@at) && @campaign.inbox.present? && @campaign.tracking_template.present?
  end

  # Continua: el que pasa del tope del día queda omitido. Por lote se reparte (batch_day_offset).
  # Campaña con Vendedor IA: no se omite; el tope del día lo cuida SendGate al mandar (pasa al día siguiente).
  def daily_cap_reached?
    return false if @campaign.daily_cap.blank? || !@campaign.continuous? || @campaign.motor2?

    day = @at.in_time_zone(TrackingCampaigns::Zone.name(@campaign.inbox))
    @campaign.entries.enrolled.where(created_at: day.all_day).count >= cap_today(day)
  end

  # Campaña con Vendedor IA calentando el dominio: el tope de hoy sube cada día desde que empezó (Motor2Brief).
  def cap_today(day)
    return @campaign.daily_cap unless warmup?

    started = (@campaign.scheduled_for || @campaign.created_at).in_time_zone(day.time_zone).to_date
    TrackingCampaigns::Motor2Brief.warmup_cap(@campaign.daily_cap, (day.to_date - started).to_i)
  end

  def warmup? = @campaign.motor2? && @campaign.brief.to_h['warmup'] == true

  # prospeccion V3: por lote, con tope, el inscrito número n sale el día hábil n / tope.
  def batch_day_offset
    return 0 if @campaign.continuous? || @campaign.daily_cap.blank?
    return TrackingCampaigns::Motor2Brief.warmup_day(@campaign.entries.enrolled.count, @campaign.daily_cap) if warmup?

    @campaign.entries.enrolled.count / @campaign.daily_cap
  end

  # Campaña con Vendedor IA: si otra campaña 2.0 ya le ESCRIBIÓ hace menos de rest_days, se omite (no saturar).
  # 2026-12-15: solo cuenta a quien de verdad se le mandó un mensaje (antes bastaba con estar en la lista de otra campaña,
  # aunque nunca le saliera nada) y, de inicio, solo las campañas del mismo canal (rest_all_channels: todas).
  def recently_contacted?
    days = @campaign.motor2? && !@campaign.test_run? ? @campaign.brief.to_h['rest_days'].to_i : 0
    return false unless days.positive?

    self.class.recent_sends(@campaign, days).exists?(contact_id: @contact.id)
  end

  # Campaña con IA: otra le escribió hace poco, o pidió no recibir campañas de este tipo.
  def rest_reason
    return 'recently_contacted' if recently_contacted?

    'excluded_label' if excluded_label?
  end

  # Campaña con IA: el que pidió no recibir campañas de este tipo (su etiqueta «no…», TrackingCampaigns::CampaignKit)
  # no se inscribe. La baja general (opted_out) es aparte.
  def excluded_label?
    return false unless @campaign.motor2? && !@campaign.test_run?

    title = TrackingCampaigns::CampaignKit.label(@campaign.brief, 'opt_out')
    title.present? && @contact.label_list.include?(title)
  end

  def active_tracking?
    close_stale_trackings! if @campaign.motor2?
    ContactTracking.exists?(contact_id: @contact.id, inbox_id: @campaign.inbox_id, status: ACTIVE_STATUSES)
  end

  STALE_AFTER = 7.days

  # Campaña con Vendedor IA: el seguimiento «solo contesta» del agente de la bandeja (o uno que quedó pausado tras un
  # relevo) no tiene toques pendientes; si lleva STALE_AFTER sin moverse, ya no detiene la campaña nueva: se cierra.
  # Uno con toques por salir (pending/scheduled) o con plática reciente sí la detiene.
  def close_stale_trackings!
    ContactTracking.where(contact_id: @contact.id, inbox_id: @campaign.inbox_id).where('updated_at < ?', STALE_AFTER.ago)
                   .where("status = 'paused' OR (status = 'active' AND (scheduled_for IS NULL OR scheduled_for > ?))", 1.year.from_now)
                   .update_all(status: 'completed', updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  def contactability
    reusable = builder.existing_conversation.present?
    channel_contactability(@contact, @campaign.inbox.channel_type, reusable: reusable)
  end

  def builder
    @builder ||= TrackingCampaigns::TrackingBuilder.new(@campaign, @contact, agent: @agent, note: note,
                                                                             conversation: @conversation)
  end

  def live_conversation?
    @source == 'automation' && @conversation.present? && @conversation.inbox_id == @campaign.inbox_id
  end

  # El intervalo de reintento de la plantilla, con los mismos valores por defecto que la
  # acción "Asignar Agente IA" (1 día).
  def follow_up_delay
    template = @campaign.tracking_template
    value = template.retry_interval_value.presence || 1
    unit = template.retry_interval_unit
    if @campaign.motor2?
      value, unit = TrackingCampaigns::Motor2Brief.tracking_touches(@campaign).values_at(:retry_interval_value,
                                                                                         :retry_interval_unit)
    end
    case unit
    when 'minutes' then value.minutes
    when 'hours' then value.hours
    else value.days
    end
  end

  # La inscripción se guarda PRIMERO, sola: si otra ganó la carrera, el índice único salta
  # acá y no se crea un segundo seguimiento. No va todo en una transacción porque el
  # seguimiento encola un job, y el job podría correr antes del commit y no encontrarlo.
  # Si crear el seguimiento falla, la inscripción se deshace y el error sube.
  def enroll(send_at)
    entry = create_entry(status: 'enrolled')
    begin
      entry.update!(contact_tracking_id: builder.create!(scheduled_for: send_at))
    rescue StandardError
      entry.destroy
      raise
    end
    entry
  end

  # Campaña con IA: si no sale luego luego (fin de semana, horario de la bandeja, tope del día), Resultados lo dice desde
  # que se lanza («en espera»: TrackingCampaigns::SendWaits), no hasta que le toca salir.
  def mark_wait(entry, send_at)
    wanted = [@at + @campaign.entry_delay_minutes.to_i.minutes, @campaign.scheduled_for].compact.max
    return if !@campaign.motor2? || live_conversation? || send_at <= wanted + 1.minute

    TrackingCampaigns::SendWaits.mark!(entry.contact_tracking, batch_day_offset.positive? ? 'daily_cap' : 'hours', send_at)
  end

  def note
    return nil unless @source == 'automation'

    rule = @automation_rule ? " por la automatización \"#{@automation_rule.name}\"" : ''
    "📋 Inscrito en la campaña \"#{@campaign.name}\"#{rule}"
  end

  def skip(reason)
    create_entry(status: 'skipped', reason: reason)
  end

  def create_entry(status:, reason: nil)
    @campaign.entries.create!(account_id: @campaign.account_id, contact: @contact, source: @source, status: status,
                              reason: reason, conversation: @conversation, automation_rule: @automation_rule)
  end
end

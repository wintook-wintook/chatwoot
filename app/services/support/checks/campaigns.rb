# Agente de soporte · capa ① campañas (docs/agente_soporte_plan.md F6): «no salen mis campañas», «¿por qué mi campaña
# no le llegó a nadie?».
#   Support::Checks::Campaigns.new(account:, user:, grant:, zone:).call                    → las campañas vivas, de un vistazo
#   …call(campaign_id: 7)  /  …call(name: 'Buen Fin')                                     → una a fondo
# Solo con permiso de «Campañas» (la pantalla muestra todas las de la cuenta a quien lo tiene).
# A fondo:
#   estado (guardada sin lanzar · programada · pausada por ti / por un error y por cuál · terminada) y su ventana ·
#   la bandeja (Support::Checks::Channels, solo sus problemas) · las plantillas de WhatsApp de cada intento (aprobada,
#   rechazada, pausada o ya no existe) · los contactos omitidos por motivo (las mismas palabras de la pantalla) ·
#   los envíos (TrackingCampaigns::DeliveryStats) y por qué fallaron (Support::ErrorCatalog) · los que esperan turno.
class Support::Checks::Campaigns
  LABELS_PATH = Rails.root.join('app/javascript/dashboard/i18n/locale/es/campaigns2.json')
  WHERE = 'Agentes IA › Campañas › «%<name>s»'.freeze
  # Omitidos que son lo esperado (no hay nada que arreglar).
  EXPECTED_SKIPS = %w[already_enrolled active_tracking opted_out internal_use excluded_label recently_contacted].freeze
  OVERVIEW_MAX = 10
  RECENT = 30.days

  def self.skip_labels = @skip_labels ||= JSON.parse(LABELS_PATH.read).dig('CAMPAIGNS2', 'RESULTS', 'SKIPPED').freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(campaign_id: nil, name: nil)
    raise ArgumentError, 'No tienes acceso a Campañas: pídeselo al Administrador.' unless @grant.allowed?('campaigns')
    return overview if campaign_id.blank? && name.blank?

    campaign = find_campaign(campaign_id, name)
    Support::Report.new(check: 'campaign', target: "Campaña «#{campaign.name}»", findings: campaign_findings(campaign).compact)
  end

  private

  def campaigns = @account.tracking_campaigns.real
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  def where(campaign) = format(WHERE, name: campaign.name)

  def find_campaign(campaign_id, name)
    found = campaign_id.present? ? campaigns.find_by(id: campaign_id) : nil
    found ||= campaigns.where('name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(name.to_s)}%").order(created_at: :desc).first if name.present?
    found || raise(ArgumentError, 'No encontré esa campaña.')
  end

  # Las vivas y las que terminaron hace poco: una línea cada una con su peor estado. Si solo una falla, esa va a fondo: su motivo y qué hacer.
  def overview
    list = campaigns.where(status: %w[saved draft running paused]).or(campaigns.where(updated_at: RECENT.ago..))
                    .order(updated_at: :desc).limit(OVERVIEW_MAX).to_a
    findings = list.map { |campaign| overview_line(campaign) }
    findings = [Support::Finding.new(code: 'campaign.none', status: 'ok', title: 'No tienes campañas en curso')] if findings.empty?
    Support::Report.new(check: 'campaign', target: 'Tus campañas', findings: findings + only_failing(list.zip(findings)))
  end

  def overview_line(campaign)
    report = Support::Report.new(check: 'campaign', findings: campaign_findings(campaign, quick: true).compact)
    problems = report.problems.map(&:title)
    Support::Finding.new(code: 'campaign.overview', status: report.status, title: "«#{campaign.name}»",
                         detail: problems.any? ? problems.first(3).join(' · ') : 'Sin problemas a la vista')
  end

  def only_failing(lines)
    failing = lines.select { |_campaign, line| line.status == 'fail' }
    failing.one? ? campaign_findings(failing.first.first).compact.select(&:problem?) : []
  end

  def campaign_findings(campaign, quick: false)
    findings = [state_finding(campaign), window_finding(campaign)]
    findings.concat(template_findings(campaign))
    findings.concat(delivery_findings(campaign))
    return findings if quick

    findings.concat(inbox_findings(campaign))
    findings.concat(skip_findings(campaign))
    findings.concat(email_findings(campaign)) if campaign.inbox&.email?
    findings << meta_limit_finding(campaign) << waiting_finding(campaign)
  end

  # ---- estado y ventana ----
  def state_finding(campaign)
    case campaign.status
    when 'saved'
      finding('campaign.saved', 'fail', 'Está guardada pero nunca se puso en curso', campaign,
              detail: 'Así no inscribe a nadie ni envía nada.', action: 'Ponla en curso desde la campaña.')
    when 'draft'
      finding('campaign.scheduled', 'ok', "Programada: empieza el #{at(campaign.scheduled_for)}", campaign)
    when 'paused' then paused_finding(campaign)
    when 'finished'
      finding('campaign.finished', 'ok', "Ya terminó#{" (#{at(campaign.ends_at)})" if campaign.ends_at}", campaign,
              detail: 'Terminada ya no inscribe ni envía.')
    else
      finding('campaign.running', 'ok', 'En curso', campaign)
    end
  end

  def paused_finding(campaign)
    since = campaign.paused_at && " desde el #{at(campaign.paused_at)}"
    if campaign.paused_reason.present?
      return finding('campaign.paused_by_error', 'fail', "Se pausó sola#{since} por un error que haría fallar todos los envíos", campaign,
                     detail: campaign.paused_reason.to_s.truncate(300),
                     action: 'Corrige lo que dice el error (normalmente la plantilla o la conexión con Meta) y reanuda la campaña.')
    end

    finding('campaign.paused_by_hand', 'warn', "Está en pausa#{since} (la pausaron a mano)", campaign,
            detail: 'En pausa no envía, y la IA tampoco contesta en sus conversaciones.', action: 'Reanúdala para que siga.')
  end

  def window_finding(campaign)
    return unless %w[draft running].include?(campaign.status) && campaign.ends_at && campaign.ends_at < Time.current

    finding('campaign.window_closed', 'warn', "Su ventana terminó el #{at(campaign.ends_at)}", campaign,
            detail: 'Ya no inscribe a nadie nuevo.', action: 'Si debe seguir, cambia la fecha de fin.')
  end

  # ---- bandeja ----
  def inbox_findings(campaign)
    unless campaign.inbox
      return [finding('campaign.no_inbox', 'fail', 'La campaña no tiene bandeja para enviar', campaign,
                      action: 'Elige su bandeja.')]
    end

    report = Support::Checks::Channels.new(account: @account, user: @user, grant: @grant, zone: @zone)
                                      .call(inbox_id: campaign.inbox_id, deep: false)
    report.problems.reject { |item| item.code.end_with?('.quiet', '.no_inbound', '.failed_messages') }
  rescue ArgumentError
    [] # no está en esa bandeja: no se revisa por él
  end

  # Rebotes, esperas, la lista subida y el dominio (F5).
  def email_findings(campaign)
    Support::Checks::Rules::Prospecting.new(account: @account, user: @user, grant: @grant, zone: @zone).campaign_findings(campaign)
  end

  # ---- plantillas de WhatsApp ----
  def template_names(campaign)
    names = campaign.engine == '2' ? campaign.touches.to_h['templates'] : campaign.tracking_template&.whatsapp_templates
    Array(names).map { |name| name.is_a?(Hash) ? name['name'] : name }.map(&:to_s).compact_blank.uniq
  end

  def template_findings(campaign)
    channel = campaign.inbox&.channel
    return [] unless channel.is_a?(Channel::Whatsapp)

    known = Array(channel.message_templates).group_by { |template| template['name'] }
    template_names(campaign).filter_map { |name| template_finding(campaign, name, known[name]) }
  end

  def template_finding(campaign, name, versions)
    statuses = Array(versions).map { |template| template['status'].to_s.downcase }.uniq
    return if statuses.include?('approved')

    title = if statuses.empty?
              "La plantilla «#{name}» ya no existe en Meta"
            else
              "La plantilla «#{name}» no está aprobada (#{statuses.join(', ')})"
            end
    finding('campaign.template_not_approved', 'fail', title, campaign,
            detail: 'A quien no te ha escrito solo se le puede mandar una plantilla aprobada.',
            action: 'Elige otra plantilla aprobada para ese intento, o corrígela en Meta y espera su aprobación.')
  end

  # ---- contactos omitidos ----
  def skip_findings(campaign)
    counts = campaign.entries.where(status: 'skipped').group(:reason).count
    enrolled = campaign.entries.where(status: 'enrolled').count
    findings = counts.sort_by { |_, count| -count }.map do |reason, count|
      label = self.class.skip_labels.fetch(reason.to_s, "Omitidos: #{reason}")
      finding("campaign.skipped.#{reason}", EXPECTED_SKIPS.include?(reason) ? 'ok' : 'warn', "#{label}: #{count}", campaign)
    end
    findings.unshift(enrolled_finding(campaign, enrolled, counts.values.sum))
  end

  def enrolled_finding(campaign, enrolled, skipped)
    if enrolled.zero? && %w[running finished paused].include?(campaign.status)
      detail = campaign.continuous? ? 'Es continua: la inscriben las automatizaciones, y ninguna ha metido a nadie.' : nil
      return finding('campaign.nobody_enrolled', 'fail', "No ha inscrito a nadie#{" (#{skipped} omitidos)" if skipped.positive?}", campaign,
                     detail: detail, action: 'Revisa la audiencia (segmento o etiqueta) o la automatización que la alimenta.')
    end

    finding('campaign.enrolled', 'ok', "Inscritos: #{enrolled}", campaign)
  end

  # ---- envíos ----
  # Ojo: DeliveryStats cuenta con Hash.new(0): lo que no hay vale 0, también failure_reasons (de ahí el fetch).
  def delivery_findings(campaign)
    stats = TrackingCampaigns::DeliveryStats.new([campaign.id]).call[campaign.id]
    return [] if stats.blank?

    summary = %i[delivered sent unconfirmed retrying failed].filter_map { |key| "#{DELIVERY_NAMES[key]}: #{stats[key]}" if stats[key].to_i.positive? }
    findings = [finding('campaign.deliveries', stats[:failed].to_i.positive? ? 'warn' : 'ok', 'Envíos', campaign, detail: summary.join(' · '))]
    findings + stats.fetch(:failure_reasons, []).map { |reason| failure_finding(reason) }
  end

  DELIVERY_NAMES = { delivered: 'entregados', sent: 'enviados', unconfirmed: 'sin confirmación de Meta',
                     retrying: 'reintentando', failed: 'fallaron' }.freeze

  def failure_finding(reason)
    error = reason[:code].present? ? "#{reason[:code]}: #{reason[:title]}" : reason[:title].to_s
    base = Support::ErrorCatalog.translate(provider: 'whatsapp', error: error)
    Support::Finding.from_h(base.to_h.merge('detail' => [base.detail, "#{reason[:count]} contactos"].compact.join(' · ')))
  end

  # ---- los que esperan turno ----
  def waiting_finding(campaign)
    waiting = campaign.contact_trackings.where(status: %w[pending scheduled])
    count = waiting.count
    return if count.zero?

    next_at = waiting.minimum(:scheduled_for)
    hours = campaign.respect_working_hours ? ' Respeta el horario de la bandeja: fuera de horario espera al siguiente día hábil.' : ''
    finding('campaign.waiting', 'ok', "#{count} esperan su turno#{", el siguiente sale el #{at(next_at)}" if next_at}", campaign,
            detail: "Salen poco a poco (tope del día y espera entre envíos).#{hours}")
  end

  # Ya les tocaba y no salen: el número llegó a los contactos nuevos que Meta deja escribir en 24 h.
  def meta_limit_finding(campaign)
    return unless campaign.status == 'running' && campaign.inbox && dispatched?
    return unless campaign.contact_trackings.exists?(status: %w[pending scheduled], scheduled_for: ..Time.current)

    limit = TrackingDispatch::MessagingTier.daily_limit(campaign.inbox)
    return if limit.nil? || TrackingDispatch::Claim.day_remaining(campaign.inbox).positive?

    finding('campaign.meta_daily_limit', 'warn', 'Va despacio porque el número llegó al límite diario de Meta', campaign,
            detail: "Meta deja iniciar conversación con #{limit} contactos cada 24 horas, entre todos los números de la empresa. " \
                    'Los demás salen solos conforme se libera.',
            action: 'No hace falta reenviarla. Para subir el límite, revisa en Meta la calidad del número y que su nombre esté aprobado.')
  end

  def dispatched? = TrackingDispatch.enabled_for?(@account.id)

  # where va solo cuando hay algo que hacer.
  def finding(code, status, title, campaign, **texts)
    Support::Finding.new(code: code, status: status, title: title, **texts, where: (where(campaign) if texts[:action]))
  end
end

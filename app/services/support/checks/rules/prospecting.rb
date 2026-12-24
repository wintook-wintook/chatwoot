# Soporte eficiente · F5 (docs/soporte_eficiente_plan.md), prospección por correo: «no salen los correos», «rebotan», «subí mi
# lista y no aparecen». Lo que ya deciden TrackingCampaigns::{SendGate,BounceGuard,EmailDomainCheck} y ProspectLists, sin mandar nada:
#   Support::Checks::Rules::Prospecting.new(account:, user:, grant:, zone:).call(campaign: 'Talleres')     → la campaña a fondo
#   …call(customer: 'juan@taller.mx')                                                                  → por qué no le llega a ese
#   …campaign_findings(campaign)  → solo lo del correo; lo agrega Support::Checks::Campaigns a las campañas por correo
class Support::Checks::Rules::Prospecting
  WHERE = 'Agentes IA › Campañas › «%<name>s»'.freeze
  WAITS = { 'hours' => 'fuera de horario', 'daily_cap' => 'por el tope de envíos del día',
            'frequency' => 'porque otra campaña les escribió hace menos de 24 horas' }.freeze
  DISCARDED = { 'invalid' => 'sin correo o mal escrito', 'duplicate' => 'repetidos', 'role' => 'de rol (info@, ventas@…)',
                'suppressed' => 'se dieron de baja o rebotaron antes', 'undeliverable' => 'de dominios que no reciben correo' }.freeze
  LIVE = %w[pending scheduled active].freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(campaign: nil, customer: nil)
    raise ArgumentError, 'No tienes acceso a Campañas: pídeselo al Administrador.' unless @grant.allowed?('campaigns')
    return report("«#{customer}» en prospección", person_findings(find_person(customer))) if customer.present?

    whole = Support::Checks::Campaigns.new(account: @account, user: @user, grant: @grant, zone: @zone)
    key = campaign.to_s.match?(/\A\d+\z/) ? :campaign_id : :name
    result = whole.call(key => campaign.presence || email_campaigns.first&.name)
    report(result.target, result.findings)
  end

  def campaign_findings(campaign)
    [bounce_finding(campaign), wait_finding(campaign), list_finding(campaign), *domain_findings(campaign)].compact
  end

  private

  def report(target, findings) = Support::Report.new(check: 'module_rules', target: target, findings: findings.compact)
  def finding(key, status, title, **) = Support::Finding.new(code: "rules.prospecting.#{key}", status: status, title: title, **)
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  def where(campaign) = format(WHERE, name: campaign.name)

  def email_campaigns
    @account.tracking_campaigns.real.joins(:inbox).where(inboxes: { channel_type: 'Channel::Email' }).order(updated_at: :desc)
  end

  # ---- la campaña ----
  def bounce_finding(campaign)
    trackings = campaign.contact_trackings
    bounced = trackings.where(prospect_exit: 'bounced').count
    return if bounced.zero?

    sent = trackings.where('attempt_count > 0 OR last_attempt_at IS NOT NULL').count
    rate = sent.zero? ? 0 : bounced.to_f / sent
    much = rate > TrackingCampaigns::BounceGuard::MAX_RATE
    finding('bounced', much ? 'fail' : 'warn', "Rebotaron #{bounced} de #{sent} correos (#{(rate * 100).round}%)",
            detail: 'Rebota cuando la dirección no existe o ya no recibe. Con más del 5% (desde 20 envíos) la campaña se pausa sola ' \
                    'para cuidar tu dominio.',
            action: much ? 'Limpia la lista antes de reanudar.' : 'A esos ya no se les escribe hasta que corrijas su correo.', where: where(campaign))
  end

  def wait_finding(campaign)
    rows = TrackingCampaigns::SendWaits.new(campaign).summary
    return if rows.empty?

    lines = rows.map { |row| "#{row[:count]} #{WAITS[row[:reason]]} (hasta el #{at(Time.zone.parse(row[:until]))})" }
    finding('waiting', 'warn', 'Hay correos en espera; salen solos', detail: "#{lines.join(' · ')}.",
                                                                     action: 'El horario, el tope y el descanso se cambian en sus reglas de envío.',
                                                                     where: where(campaign))
  end

  def list_finding(campaign)
    list = ProspectList.where(account_id: @account.id, tracking_campaign_id: campaign.id).order(:id).last
    return unless list

    info = list.summary
    dropped = info[:discarded].map { |reason, count| "#{count} #{DISCARDED.fetch(reason, reason)}" }
    detail = [("Fuera: #{dropped.join(', ')}." if dropped.any?), quarantine_text(info)].compact.join(' ')
    finding('list', dropped.any? ? 'warn' : 'ok', "La lista «#{list.name}»: de #{info[:rows]} renglones entraron #{info[:valid]}",
            detail: detail, action: ('Corrige esos correos y vuelve a subir la lista.' if dropped.any?), where: (where(campaign) if dropped.any?))
  end

  def quarantine_text(info)
    return if info[:quarantined].zero?

    "#{info[:quarantined]} no salen en Contactos hasta que contesten o den clic: es a propósito, para no llenarte de contactos " \
      'que nunca respondieron.'
  end

  # ---- el dominio ----
  def domain_findings(campaign)
    check = TrackingCampaigns::EmailDomainCheck.call(campaign.inbox&.channel.try(:email))
    return [] if check[:error] || check[:domain].blank?
    return [free_finding(check[:domain])] if check[:free]

    missing = { spf: 'SPF', dmarc: 'DMARC' }.select { |key, _| check[key] == false }.values
    return [] if missing.empty?

    [finding('domain', 'fail', "A «#{check[:domain]}» le falta #{missing.to_sentence(locale: :es)}: tus correos pueden caer en spam o rechazarse",
             detail: 'Gmail y Yahoo lo piden a quien manda correo masivo.',
             action: 'Pídele a tu proveedor de correo los registros y agrégalos en el DNS de tu dominio.', where: 'El DNS de tu dominio')]
  end

  def free_finding(domain)
    finding('free_domain', 'warn', "Envías desde «#{domain}», un correo gratis", detail: 'Suele caer en spam cuando manda campañas.',
                                                                                 action: 'Usa una bandeja con el correo de tu dominio.')
  end

  # ---- una persona ----
  # Con «solo lo suyo», nada más los contactos que ve.
  def find_person(value)
    text = value.to_s.squish
    contacts = @grant.contacts(@account.contacts)
    contacts.from_email(text) || contacts.where('contacts.name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(text)}%").first ||
      suppressed(text) || raise(ArgumentError, "No encontré a «#{text}» entre los contactos que ves.")
  end

  def suppressed(email) = EmailSuppression.find_by(account_id: @account.id, email: email.downcase)

  def person_findings(person)
    return [suppressed_finding(person)] if person.is_a?(EmailSuppression)

    out = [out_finding(person), bounced_person(person), quarantine_finding(person)].compact
    tracking = person.contact_trackings.where(account_id: @account.id).where.not(tracking_campaign_id: nil).order(:id).last
    out << tracking_finding(tracking) if tracking
    out.presence || [finding('person.never', 'warn', 'No está en ninguna campaña', action: 'Agrégalo a la audiencia de la campaña.')]
  end

  def suppressed_finding(item)
    why = item.reason == 'bounced' ? 'rebotó antes' : 'se dio de baja'
    finding('person.suppressed', 'fail', "Está en la lista de exclusión: #{why}", detail: 'Aunque lo subas otra vez en una lista, no se le escribe.')
  end

  def out_finding(person)
    finding('person.opted_out', 'fail', 'Se dio de baja: no se le escribe en campañas') if person.opted_out?
  end

  def bounced_person(person)
    return unless person.email_bounced?

    finding('person.bounced', 'fail', "Su correo rebotó el #{at(person.email_bounced_at)}",
            detail: person.email_bounce_reason.presence, where: 'Contactos › su ficha',
            action: 'Corrige su correo en su ficha: con el nuevo se le vuelve a escribir.')
  end

  def quarantine_finding(person)
    return unless person.list_quarantine?

    finding('person.quarantine', 'ok', 'Viene de una lista: no sale en Contactos hasta que conteste o dé clic',
            detail: 'Es a propósito. Si no contesta, se borra solo después de que termina la campaña.')
  end

  def tracking_finding(tracking)
    campaign = tracking.tracking_campaign
    name = campaign&.name
    if LIVE.include?(tracking.status) && tracking.scheduled_for.future?
      return finding('person.waiting', 'ok', "Está en «#{name}»: le toca el #{at(tracking.scheduled_for)}")
    end
    return finding('person.failed', 'warn', "El envío de «#{name}» falló", detail: tracking.last_error) if tracking.last_error.present?

    last = tracking.last_attempt_at ? "último envío el #{at(tracking.last_attempt_at)}" : 'todavía sin envíos'
    finding('person.in_campaign', 'ok', "Está en «#{name}»: #{last}")
  end
end

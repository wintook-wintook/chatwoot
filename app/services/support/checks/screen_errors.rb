# Agente de soporte · capa ③ (docs/agente_soporte_plan.md F1): «lo que te salió en pantalla».
#   Support::Checks::ScreenErrors.new(account:, user:, zone:).call(days: 7, resource: 'contacts')
#   → Support::Report(check: 'screen') con un hallazgo por error distinto (recurso + acción + motivo), el más nuevo
#     primero: qué se intentaba, el mensaje que vio, cuántas veces y cuándo, y qué hacer.
# Solo los errores de ESA persona. El código del hallazgo (screen.contacts.create.email_taken) es la firma.
class Support::Checks::ScreenErrors
  DEFAULT_DAYS = 7
  MAX_DAYS = 30
  MAX_FINDINGS = 10

  def initialize(account:, user:, zone: Time.zone)
    @account = account
    @user = user
    @zone = zone
  end

  def call(days: DEFAULT_DAYS, resource: nil)
    days = days.to_i.clamp(1, MAX_DAYS)
    events = SupportErrorEvent.where(account: @account, user: @user).since(days.days.ago).order(last_at: :desc)
    events = events.where(resource: resource.to_s) if resource.present?
    groups = events.limit(200).group_by { |event| [event.resource, event.action, event.reason] }.values.first(MAX_FINDINGS)
    findings = groups.map { |group| finding(group) }
    findings = [none(days)] if findings.empty?
    Support::Report.new(check: 'screen', target: 'Lo que te salió en pantalla', findings: findings)
  end

  private

  def finding(group)
    last = group.first
    return connection_lost(group) if last.reason == Support::ErrorEvents::CONNECTION_LOST

    times = group.sum(&:occurrences)
    hint = Support::ScreenTexts.hint(last.resource, last.reason, last.fields)
    Support::Finding.new(code: "screen.#{last.resource}.#{last.action}.#{last.reason}", status: 'fail',
                         title: "No se pudo #{Support::ScreenTexts.action_label(last.resource, last.action)}",
                         detail: detail(last, times), **hint)
  end

  # warn: pasó, pero no prueba que otra cosa que no funciona sea por eso.
  def connection_lost(group)
    last = group.first
    Support::Finding.new(code: "screen.#{last.resource}.#{last.action}.#{last.reason}", status: 'warn',
                         title: "Se cortó la conexión al #{Support::ScreenTexts.action_label(last.resource, last.action)}",
                         detail: lost_detail(group), **Support::ScreenTexts.hint(last.resource, last.reason))
  end

  # Cómo quedó cada uno: puede haber uno que sí llegó y otro que no.
  def lost_detail(group)
    group.group_by(&:message).values.map { |same| detail(same.first, same.sum(&:occurrences)) }.join(' — ')
  end

  def detail(event, times)
    fields = event.fields.map { |field| Support::ScreenTexts.attribute_name(event.resource, field['attribute']) }.uniq
    [event.message.presence || (fields.any? && "Revisa: #{fields.join(', ')}"),
     "#{times} #{times == 1 ? 'vez' : 'veces'}, la última el #{event.last_at.in_time_zone(@zone).strftime('%d/%m a las %H:%M')}",
     event.screen && "en #{event.screen}"].compact_blank.join(' · ')
  end

  def none(days)
    Support::Finding.new(code: 'screen.none', status: 'ok', title: "No te salió ningún error en los últimos #{days} días",
                         detail: 'Solo quiere decir que no salió un aviso de error; no comprueba si un dato, un total o una gráfica está bien.')
  end
end

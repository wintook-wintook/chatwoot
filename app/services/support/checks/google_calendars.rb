# GO2 (docs/dali_terceros_y_correo_plan.md §6): «no veo un calendario». Lo que Google acaba de contestar (Support::GoogleLive), en palabras.
#   Support::Checks::GoogleCalendars.new(integration, live.calendars).findings   los que eligió y ya no están, y los que tiene sin elegir
#   Support::Checks::GoogleCalendars.shared(user, live.shared(correo))           qué le deja ver un compañero
class Support::Checks::GoogleCalendars
  WHERE = Support::Checks::Calendar::WHERE
  SHOWN = 5
  # permiso en Google → [estado, en palabras]
  SHARED = { 'freeBusyReader' => ['warn', 'solo si está libre u ocupado, sin títulos'],
             'reader' => ['ok', 'sus eventos, pero no puedes agendarle'],
             'writer' => ['ok', 'sus eventos y puedes agendarle'], 'owner' => ['ok', 'sus eventos y puedes agendarle'] }.freeze

  def self.finding(key, status, title, **) = Support::Finding.new(code: "calendar.#{key}", status: status, title: title, where: WHERE, **)

  def self.shared(user, seen)
    if seen[:code] == 404
      return finding('coworker.not_shared', 'fail', "#{user.name} no te ha compartido su calendario en Google",
                     action: 'Pídele que use «Compartir mi calendario» contigo.')
    end

    status, text = SHARED.fetch(seen[:access_role], ['ok', 'lo que te compartió'])
    action = "Si necesitas más, pídele a #{user.name} que te lo comparta con «Hacer cambios»." unless text.end_with?('puedes agendarle')
    finding('coworker.shared', status, "De #{user.name} ves #{text}", action: action)
  end

  # calendars: nil si Google no contestó (eso lo dice Checks::Calendar).
  def initialize(integration, calendars)
    @calendars = calendars.to_a
    @picked = integration.enabled_calendar_ids.presence || ['primary']
  end

  def findings = @calendars.empty? ? [] : [gone, hidden].compact

  private

  def finding(...) = self.class.finding(...)

  def gone
    count = (@picked - @calendars.pluck(:id) - ['primary']).size
    return if count.zero?

    title = count == 1 ? 'Un calendario que elegiste ya no está' : "#{count} calendarios que elegiste ya no están"
    finding('gone', 'warn', "#{title} en tu Google", detail: 'Se borró, o quien lo compartió te quitó el acceso.',
                                                     action: 'Pide que te lo compartan otra vez, o quítalo de «Mis calendarios».')
  end

  def hidden
    names = @calendars.reject { |item| picked?(item) }.pluck(:summary)
    return if names.empty?

    finding('not_picked', 'ok', "En Google tienes #{names.size} #{names.size == 1 ? 'calendario' : 'calendarios'} sin elegir aquí",
            detail: "#{names.first(SHOWN).map { |name| "«#{name}»" }.join(', ')}. No se ven hasta que los marques en «Mis calendarios».")
  end

  def picked?(item) = @picked.include?(item[:id]) || (item[:primary] && @picked.include?('primary'))
end

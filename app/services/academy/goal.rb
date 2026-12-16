# frozen_string_literal: true

# Academia Kontrolya — objetivo diario de «Mi capacitación» (2026-12-16).
#
# El usuario elige cuánto le dedica al día: 15 min, 30 min (lo recomendado), 1 h, 2 h o una sesión de 4 h. Con eso:
#   - «Lo de hoy»: las siguientes lecciones y ejercicios pendientes que caben en su tiempo, en orden (con un descanso de
#     10 minutos cada 50 en sesiones de 2 h o más: la atención baja después de ~50 minutos seguidos);
#   - cuánto lleva hoy y los días seguidos que ha estudiado (racha), para hacer hábito;
#   - «Repasa»: los módulos que estudió hace 3 a 14 días, para ponerse a prueba con Dali (repaso espaciado y práctica
#     de recordar, lo que más ayuda a no olvidar).
# Los minutos salen de Academy::Lessons. Se guarda en users.ui_settings['academy_goal_minutes'].
#
#   Academy::Goal.new(user:, zone:, modules:).call   (modules: los de Academy::Board, ya en JSON)
#   Academy::Goal.set!(user, 60)
class Academy::Goal
  OPTIONS = [15, 30, 60, 120, 240].freeze
  DEFAULT = 30
  SETTING = 'academy_goal_minutes'
  BREAK_EVERY = 50
  BREAK_MINUTES = 10
  REVIEW_DAYS = (3..14)
  STREAK_LOOKBACK = 60

  def self.set!(user, minutes)
    minutes = minutes.to_i
    raise ArgumentError, 'Elige 15, 30, 60, 120 o 240 minutos' unless OPTIONS.include?(minutes)

    user.update!(ui_settings: user.ui_settings.to_h.merge(SETTING => minutes))
  end

  def initialize(user:, zone:, modules:)
    @user = user
    @zone = zone || Time.zone
    @modules = modules.reject { |m| m[:tab] == 'welcome' }
  end

  def call
    today = day_minutes[today_date].to_i
    { minutes: goal, options: OPTIONS, chosen: chosen?, today_minutes: today, percent: [(today * 100 / goal), 100].min,
      met: today >= goal, streak: streak, week: week, plan: plan(goal - today), review: review }
  end

  private

  def goal = OPTIONS.include?(setting) ? setting : DEFAULT

  def setting = @user.ui_settings.to_h[SETTING].to_i

  def chosen? = OPTIONS.include?(setting)

  def today_date = Time.current.in_time_zone(@zone).to_date

  def steps = @modules.flat_map { |mod| mod[:steps].map { |step| [mod, step] } }

  # { fecha => minutos terminados ese día }
  def day_minutes
    @day_minutes ||= steps.each_with_object(Hash.new(0)) do |(_mod, step), days|
      next unless step[:status] == 'done' && step[:completed_at]

      days[step[:completed_at].in_time_zone(@zone).to_date] += step[:minutes].to_i
    end
  end

  # Días seguidos con algo estudiado; si hoy todavía no, cuenta desde ayer (no se rompe a media mañana).
  def streak
    day = day_minutes[today_date].positive? ? today_date : today_date - 1
    count = 0
    while count < STREAK_LOOKBACK && day_minutes[day].positive?
      count += 1
      day -= 1
    end
    count
  end

  # Los últimos 7 días (para la barrita de la semana).
  def week
    (0..6).map { |i| today_date - (6 - i) }.map { |d| { date: d.iso8601, minutes: day_minutes[d].to_i } }
  end

  # Lo siguiente que cabe en lo que le falta hoy (al menos un paso aunque ya cumplió).
  def plan(left)
    left = [left, 1].max
    list = []
    used = 0
    since_break = 0
    pending_steps.each do |mod, step|
      break if used >= left && list.any?

      if goal >= 120 && since_break + step[:minutes].to_i > BREAK_EVERY && list.any?
        list << { kind: 'break', minutes: BREAK_MINUTES }
        since_break = 0
      end
      list << { module_key: mod[:key], module_title: mod[:title], step_key: step[:key], title: step[:title],
                kind: step[:kind], minutes: step[:minutes] }
      used += step[:minutes].to_i
      since_break += step[:minutes].to_i
    end
    list
  end

  # Pendientes en el orden de las rutas (lo básico, tu área, los módulos, administrar); dentro de cada ruta, el módulo
  # que va empezado primero. Sin los bloqueados ni la configuración que es «para después».
  def pending_steps
    groups = Academy::Catalog::GROUPS
    ordered = @modules.sort_by.with_index do |mod, i|
      [groups.index(mod[:group]) || 0, mod[:status] == 'in_progress' ? 0 : 1, i]
    end
    ordered.flat_map { |mod| mod[:steps].select { |s| to_do?(s) }.map { |s| [mod, s] } }
  end

  def to_do?(step) = step[:status] != 'done' && !step[:blocked] && step[:level] != 'later'

  def review
    @modules.filter_map do |mod|
      last = mod[:steps].filter_map { |s| s[:completed_at] if s[:kind] == 'lesson' }.max
      next unless last && REVIEW_DAYS.cover?((today_date - last.in_time_zone(@zone).to_date).to_i)

      { module_key: mod[:key], title: mod[:title], quiz: mod[:quiz], days_ago: (today_date - last.in_time_zone(@zone).to_date).to_i }
    end.first(2)
  end
end

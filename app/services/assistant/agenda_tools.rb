# frozen_string_literal: true

# Asistente (Dali) — la agenda (my_agenda) y las personas del equipo (team_members).
#
#   my_agenda      tareas agendadas y tareas pendientes entre dos fechas, con las atrasadas. De
#                  quien pregunta o, con user_id, de otra persona del equipo (solo si su rol ve
#                  la Agenda de todos, igual que «Día de:» en Mi día).
#                  Un solo día de ±1 de hoy = la MISMA consulta de la página Mi día
#                  (Cases::TasksInboxQuery mode my_day): citas agendadas, «Mi orden de hoy» y luego
#                  por prioridad, sin lo pasado a otro día; las primeras DAY_LIMIT y cuántas más.
#                  Varios días: citas agendadas del rango + tareas que vencen o se pasaron a un día
#                  del rango (las pasadas a un día fuera del rango no salen).
#   team_members   usuarios de la empresa por nombre o correo: «mi compañero Pedro», «el día de
#                  Ana», «asígnasela a Luis». Una persona del equipo no es un contacto.
# Se incluye en Assistant::Tools.
module Assistant::AgendaTools
  TEAM_LIMIT = 8
  DAY_LIMIT = 10

  def tool_my_agenda(args)
    person = agenda_person(args['user_id'])
    return person if person.is_a?(Hash)

    remember_team([person]) unless person == @user

    from, to = agenda_range(args)
    base = { person: person == @user ? 'tú' : person.name }
    return base.merge(my_day_like_page(from.to_date, person)) if page_day?(from, to)

    base.merge(meetings: my_meetings(from..to, person), tasks: my_tasks(from.to_date, to, person),
               overdue_note: 'tasks incluye las atrasadas (vencimiento antes de hoy).')
  end

  def tool_team_members(args)
    q = args['query'].to_s.strip
    return { team_members: team_refs(@account.users.order(:name).limit(TEAM_LIMIT).to_a) } if q.blank?

    users = team_matches(q)
    remember_team(users) if users.size <= 3
    return { team_members: team_refs(users) } if users.any?

    # «Llamar a jane»: si no es del equipo, casi siempre es un cliente. Sin esto el modelo
    # se quedaba preguntando «¿es un contacto?».
    { team_members: [], note: "«#{q}» no es del equipo: búscalo como cliente con search y sigue con lo que pidió." }
  end

  # Personas del equipo que se encontraron en este turno: van al historial («[Equipo: José Luis Pérez = user_id 12]»)
  # para que «¿y la de hoy?» no lo vuelva a buscar (Assistant::History).
  def team_now = @team_now.to_a.uniq

  # Por palabras y sin acentos ni mayúsculas (2026-11-30): «jose luis» = «José Luis Pérez» = «Luis José».
  # Primero las que tienen todas las palabras; si no hay, las que tienen alguna (Dali pregunta cuál).
  def team_matches(query)
    words = team_words(query)
    people = team_index
    found = people.select { |_u, text| words.all? { |w| text.include?(w) } }
    found = people.select { |_u, text| words.any? { |w| text.include?(w) } } if found.empty?
    found.first(TEAM_LIMIT).map(&:first)
  end

  # [usuario, «nombre apodo correo» sin acentos].
  def team_index
    @account.users.order(:name).map { |u| [u, team_words("#{u.name} #{u.display_name} #{u.email}").join(' ')] }
  end

  def team_refs(users)
    roles = @account.account_users.where(user_id: users.map(&:id)).includes(:access_role).index_by(&:user_id)
    users.map { |u| team_ref(u, roles[u.id]) }
  end

  # Solo las que siguen agendadas (las realizadas o «no asistió» ya no son pendientes del día).
  def my_meetings(range, person = @user)
    @account.case_meetings.for_user(person.id).where(starts_at: range, status: :scheduled)
            .order(:starts_at).limit(30).map { |m| meeting_ref(m) }
  end

  # Vencen hasta `until_time` o se pasaron a un día del rango; las pasadas a un día fuera
  # del rango (antes o después) no salen.
  def my_tasks(first_day, until_time, person = @user)
    last_day = until_time.to_date
    scope = @account.case_tasks.pending.where(assignee_id: person.id)
    scope.where(planned_on: first_day..last_day)
         .or(scope.where(planned_on: nil, due_at: ..until_time))
         .or(scope.where(planned_on: ...first_day, due_at: ..until_time))
         .order(:due_at).limit(30).map { |t| task_ref(t) }
  end

  private

  def agenda_range(args)
    from = @zone.parse(args['from'].to_s)&.beginning_of_day || @zone.now.beginning_of_day
    [from, @zone.parse(args['to'].to_s)&.end_of_day || from.end_of_day]
  end

  # Un solo día que la página Mi día sabe mostrar (Cases::MyDayPlan.day_from acepta ±1 de hoy).
  def page_day?(from, to)
    day = from.to_date
    day == to.to_date && (day - @zone.today).abs <= 1
  end

  # Lo mismo que la página Mi día (y la tarjeta del Resumen), con la misma consulta.
  def my_day_like_page(day, person)
    params = { mode: 'my_day', assignee_id: person.id.to_s, day: day.iso8601, tz: @zone.tzinfo.name }
    result = Cases::TasksInboxQuery.new(account: @account, current_user: @user, params: params.with_indifferent_access).call
    tasks = result[:rows].map(&:first)
    planned = result[:planned_ids]
    shown = tasks.first(DAY_LIMIT).map { |t| task_ref(t).merge(planned.include?(t.id) ? { in_my_order: true } : {}) }
    { meetings: result[:agenda].map { |m| meeting_ref(m) }, tasks: shown, more_tasks: result[:total] - shown.size,
      later_count: result[:later_count],
      note: 'Igual que la página Mi día: tasks en su orden (primero «Mi orden de hoy», luego por prioridad). ' \
            'Si more_tasks > 0 di cuántas más hay en Mi día; later_count son las pasadas a otro día.' }
  end

  # La persona de la agenda: quien pregunta, u otra del equipo si su rol ve la Agenda de todos.
  def agenda_person(user_id)
    return { error: 'Tu rol no tiene la Agenda.' } unless @grant.allowed?(:agenda)
    return @user if user_id.blank? || user_id.to_i == @user.id
    return { error: 'Solo puedes ver tu propia agenda: tu rol ve solo lo suyo en Agenda.' } unless Assistant::Capabilities.team_view?(@grant)

    @account.users.find_by(id: user_id) || { error: 'No encontré a esa persona en tu equipo.' }
  end

  # Palabras sin acentos; las de 1–2 letras («de», «la») no cuentan.
  def team_words(text) = I18n.transliterate(text.to_s.downcase).scan(/[a-z0-9@._-]{3,}/)

  def remember_team(users)
    (@team_now ||= []).concat(users.map { |u| { 'id' => u.id, 'name' => u.name } })
  end

  def team_ref(user, account_user)
    role = account_user&.access_role&.key || account_user&.role # administrator, supervisor, seller, technician…
    { id: user.id, name: user.name, email: user.email, role: role, you: user.id == @user.id || nil }.compact
  end
end

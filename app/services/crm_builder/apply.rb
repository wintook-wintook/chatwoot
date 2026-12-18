# frozen_string_literal: true

# Plan-Constructor-CRM K1 — «Construir»: aplica el plano con las piezas que ya existen y guarda lo que creó para poder
# deshacerlo (CrmBuilder::Undo). Nunca borra: lo que sobra se queda; apagar un módulo solo lo oculta.
#   módulos            Kontrolya::Modules#set_enabled!
#   tipos de caso      Cases::QuickSetup (el de «Arma tu cuenta con Dali»)
#   taller             Workshop::Setup (al prender su módulo: «Servicio en taller» y la mano de obra)
#   motivos / tareas   case_outcome_reasons / task_outcomes
#   unidades / equipo  las plantillas de UnitSales::Presets y Workshop::Presets
#   tipos de cita      CrmBuilder::Appointments (servicios y quién atiende por nombre)
#   agentes            Motor2::Functions::Form, APAGADOS y sin bandeja (el Administrador elige su bandeja y los prende)
#   horario            solo en las bandejas que aún no tienen
#   tono               el de «Cómo habla tu empresa» (AgentBase::CompanyVoice); se guarda el de antes
#
#   CrmBuilder::Apply.new(blueprint, user).call → el blueprint queda «built» con result y regresa el borrador nuevo
class CrmBuilder::Apply
  DAYS = 0..6 # working_hours.day_of_week: 0 = domingo

  def initialize(blueprint, user)
    @blueprint = blueprint
    @account = blueprint.account
    @user = user
    @result = { 'modules' => {}, 'done' => [], 'skipped' => [] }
  end

  def call
    changes = CrmBuilder::Diff.new(CrmBuilder::Snapshot.new(@account).call, @blueprint.data).changes
    ActiveRecord::Base.transaction do
      changes.group_by { |c| c['area'] }.each { |area, list| send("apply_#{area}", list) }
      @blueprint.update!(status: 'built', built_at: Time.current, result: @result, user: @user)
    end
    next_draft
  end

  private

  def apply_modules(list)
    access = Kontrolya::Modules.new(@account)
    list.each do |change|
      @result['modules'][change['key']] = access.enabled?(change['key'])
      access.set_enabled!(change['key'], change['action'] == 'on')
      done(change)
    rescue ArgumentError => e
      skip(change, e.message)
    end
  end

  def apply_case_types(list)
    types = list.map { |c| { name: c['name'], case_class: c['case_class'], stages: c['stages'] } }
    setup = Cases::QuickSetup.new(@account, types: types)
    return list.each { |c| skip(c, setup.problems.join(' ')) } if setup.problems.any?

    created = setup.call[:created]
    @result['case_type_ids'] = @account.case_types.where(name: created).pluck(:id)
    list.each { |c| done(c) }
  end

  def apply_workshop_setup(list)
    change = list.first
    return skip(change, 'el módulo Taller no quedó prendido') unless Kontrolya::Modules.new(@account).open?('workshop')

    setup = Workshop::Setup.new(@account).call
    @result['case_type_ids'] = Array(@result['case_type_ids']) + [setup[:case_type].id] if setup[:activated]
    @result['workshop_labor_id'] = setup[:labor].id if setup[:labor_created]
    done(change)
  end

  def apply_reasons(list)
    @result['reason_ids'] = list.map do |change|
      scope = @account.case_outcome_reasons.where(outcome: change['outcome'])
      done(change)
      scope.create!(label: change['name'], position: scope.maximum(:position).to_i + 1).id
    end
  end

  def apply_task_outcomes(list)
    @result['task_outcome_ids'] = list.map do |change|
      scope = @account.task_outcomes.where(purpose: :report)
      done(change)
      scope.create!(label: change['name'], position: scope.maximum(:position).to_i + 1).id
    end
  end

  def apply_unit_types(list)
    @result['unit_type_ids'] = list.map do |change|
      done(change)
      UnitType.create!(UnitSales::Presets.find(change['key']).merge('account_id' => @account.id, 'position' => next_position(UnitType))).id
    end
  end

  def apply_equipment_types(list)
    @result['equipment_type_ids'] = list.map do |change|
      done(change)
      EquipmentType.create!(Workshop::Presets.find(change['key']).merge('account_id' => @account.id, 'position' => next_position(EquipmentType))).id
    end
  end

  # Las encuestas con su «cuándo se manda» de la plantilla (Plan-Encuestas).
  def apply_surveys(list)
    @result['survey_ids'] = list.map do |change|
      done(change)
      Surveys::Presets.create!(@account, change['key'], user: @user, with_trigger: true).id
    end
  end

  # Lo que no encontró (un servicio o una persona escrita distinto) se avisa para que lo agregue en su pantalla.
  def apply_appointment_types(list)
    @result['appointment_type_ids'] = list.map do |change|
      type, missing = CrmBuilder::Appointments.create!(@account, change)
      done(change)
      @result['skipped'] << "#{change['label']}: no encontré #{missing.join(', ')}; agrégalo en Tipos de cita" if missing.any?
      type.id
    end
  end

  # Las piezas de catálogo (productos, respuestas, etiquetas, contratos, obligaciones, datos del contacto, equipos y
  # campañas en borrador) y el ejemplo para aprender (CrmBuilder::Extras).
  def apply_extras(list) = @result['extras'] = CrmBuilder::Extras.apply!(@account, @user, list, @result)

  # Encuestas con preguntas propias: crea o actualiza por nombre (CrmBuilder::SurveyForms).
  def apply_survey_forms(list) = @result['survey_forms'] = CrmBuilder::SurveyForms.apply!(@account, @user, list, @result)

  def apply_examples(_list) = @result['example'] = CrmBuilder::Extras.apply_example!(@account, @user, @result)

  def apply_agents(list)
    @result['agent_ids'] = list.filter_map do |change|
      settings = { 'objective' => change['objective'], 'price_source' => change['price_source'] }
                 .merge(change.slice('qualify_actions', 'qualify_handoff'), agent_booking(change)).compact
      agent = Motor2::Functions::Form.new(@account, { kind: change['kind'], name: change['name'], display_name: change['name'],
                                                      enabled: false, inbox_ids: [], settings: settings }, user: @user).save
      next skip(change, agent.errors.full_messages.join(', ')) unless agent.persisted?

      done(change)
      agent.id
    end
  end

  # Con qué tipo de cita agenda (el que se acaba de crear o ya tenía, por nombre) y cómo la ofrece.
  def agent_booking(change)
    name = change['appointment_type'].to_s.downcase
    type = name.present? && AppointmentType.where(account_id: @account.id).find_by('LOWER(name) = ?', name)
    type ? { 'appointment_type_id' => type.id, 'appointment_offer' => change['appointment_offer'] || 'slots' } : {}
  end

  # Solo las bandejas sin horario; se guarda el de antes para deshacerlo.
  def apply_working_hours(list)
    change = list.first
    rows = hour_rows(change['hours'])
    @result['inbox_hours'] = @account.inboxes.where(working_hours_enabled: false).map do |inbox|
      before = inbox.working_hours.map { |h| h.slice(*OutOfOffisable::OFFISABLE_ATTRS) }
      inbox.update_working_hours(rows)
      inbox.update!(working_hours_enabled: true)
      { 'inbox_id' => inbox.id, 'before' => before }
    end
    done(change)
  end

  # Las bandejas sin escalamiento; lo escalado va a quien construye si es de la bandeja (si no, no la vería), si no a un
  # administrador de la bandeja o a otro de sus miembros. Se guarda lo de antes para deshacerlo.
  def apply_escalation(list)
    change = list.first
    @result['inbox_escalation'] = @account.inboxes.where.not(channel_type: 'Channel::Internal').filter_map do |inbox|
      before = Conversations::Escalation::Settings.for(inbox)
      target = escalation_target(inbox)
      next if before['enabled'] || target.nil?

      error = Conversations::Escalation::Settings.save(inbox, change['times'].merge('enabled' => true, 'target_type' => 'user',
                                                                                    'target_id' => target, 'reassign' => true))
      { 'inbox_id' => inbox.id, 'before' => before } unless error
    end
    done(change)
  end

  def apply_company_tone(list)
    change = list.first
    voice = AgentBase::CompanyVoice.get(@account)
    @result['company_tone_before'] = voice['tone'].to_s
    AgentBase::CompanyVoice.update!(@account, voice.merge('tone' => change['tone']))
    done(change)
  end

  def apply_format_notes(list)
    change = list.first
    format = AgentBase::MessageFormat.get(@account)
    @result['format_notes_before'] = format['notes'].to_s
    AgentBase::MessageFormat.update!(@account, format.merge('notes' => change['notes']))
    done(change)
  end

  def escalation_target(inbox)
    ids = inbox.inbox_members.pluck(:user_id)
    return @user.id if ids.include?(@user.id)

    @account.account_users.where(user_id: ids, role: :administrator).pick(:user_id) || ids.first
  end

  def hour_rows(hours)
    open_h, open_m = hours['open'].split(':').map(&:to_i)
    close_h, close_m = hours['close'].split(':').map(&:to_i)
    times = { 'open_hour' => open_h, 'open_minutes' => open_m, 'close_hour' => close_h, 'close_minutes' => close_m }
    closed = times.transform_values { nil }
    DAYS.map do |day|
      on = hours['days'].include?(day.zero? ? 7 : day)
      { 'day_of_week' => day, 'closed_all_day' => !on, 'open_all_day' => false }.merge(on ? times : closed)
    end
  end

  def next_position(model) = model.where(account_id: @account.id).maximum(:position).to_i + 1

  def done(change) = @result['done'] << change['label']

  def skip(change, why)
    @result['skipped'] << "#{change['label']}: #{why}"
    nil
  end

  # La plática sigue en un borrador nuevo con el mismo plano (para remodelar después).
  # Con los módulos como quedaron (un módulo que prendió una pieza, p. ej. Agenda avanzada, ya no sale «Apagar» al
  # volver a construir) y un mensaje de que ya se construyó (antes la plática seguía en «presiona Construir»).
  def next_draft
    modules = @blueprint.data['modules'].to_h.merge(CrmBuilder::Snapshot.new(@account.reload).call['modules'])
    data = @blueprint.data.merge('workshop_setup' => false, 'modules' => modules)
    AccountBlueprint.create!(account_id: @account.id, user: @user, data: data, messages: @blueprint.messages + [built_message])
  end

  def built_message
    lines = @result['done'].map { |line| "• #{line}" }
    lines += @result['skipped'].map { |line| "• No se pudo: #{line}" }
    { 'role' => 'assistant', 'at' => Time.current.iso8601,
      'content' => "¡Listo, ya quedó construido!\n#{lines.join("\n")}\n¿Qué más agregamos a tu Kontrolya?" }
  end
end

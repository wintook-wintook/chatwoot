# frozen_string_literal: true

# Plan-Constructor-CRM K3 — el antes y el después: lo que «Construir» haría con este plano sobre la cuenta de hoy.
# Nunca borra: solo agrega, prende o apaga módulos (apagar solo oculta) y pone horario donde no hay.
#
#   CrmBuilder::Diff.new(snapshot, plan).changes
#   → [{ 'area' => 'modules', 'action' => 'on', 'key' => 'workshop', 'label' => 'Prender el módulo Taller' }, …]
#   y lo que ya tiene: #kept → [{ 'area' => 'case_types', 'label' => 'Ventas (ya lo tienes)' }]
class CrmBuilder::Diff
  DAY_NAMES = %w[_ lun mar mié jue vie sáb dom].freeze
  PRESET_WORDS = { 'unit_types' => 'Tipo de unidad', 'surveys' => 'Encuesta' }.freeze
  TONE_WORDS = { 'cercano' => 'cercano y amable (de tú)', 'formal' => 'formal y respetuoso (de usted)',
                 'directo' => 'directo y práctico (de tú)' }.freeze

  def initialize(snapshot, plan)
    @now = snapshot
    @plan = plan
    @kept = []
  end

  def changes
    @changes ||= modules + case_types + workshop_setup + reasons + task_outcomes + type_presets('unit_types', UnitSales::Presets, 'unit_sales') +
                 type_presets('equipment_types', Workshop::Presets, 'workshop') + type_presets('surveys', Surveys::Presets, 'surveys') +
                 # Los productos antes que los tipos de cita (que buscan sus servicios por nombre); el ejemplo al último.
                 extras + appointment_types + agents + account_wide + CrmBuilder::Extras.example_change(@now, @plan)
  end

  def account_wide = working_hours + escalation + company_tone + format_notes

  # 2026-12-18: también las encuestas con preguntas propias (CrmBuilder::SurveyForms).
  def extras = CrmBuilder::Extras.changes(@now, @plan) { |area, name| keep(area, name) } + survey_forms

  def survey_forms = CrmBuilder::SurveyForms.changes(@now, @plan) { |name| keep('surveys', name) }

  def kept
    changes
    @kept
  end

  private

  # Prende los que pide el plano o una pieza; apaga solo los que el Administrador apagó a mano en el plano (un módulo
  # que se prendió después en Ajustes no se apaga solo porque el plano es de antes).
  def modules
    names = Kontrolya::Modules::CATALOG
    wanted_modules.filter_map do |key, on|
      next if @now['modules'].to_h[key] == on

      { 'area' => 'modules', 'action' => on ? 'on' : 'off', 'key' => key,
        'label' => "#{on ? 'Prender' : 'Apagar'} el módulo #{names.dig(key, 'name')}" }
    end
  end

  def wanted_modules
    required = required_modules
    wanted = @plan['modules'].to_h.select { |_, on| on }.merge(required)
    Array(@plan['modules_off']).each { |key| wanted[key] = false unless required[key] }
    wanted
  end

  # Las plantillas de unidad o de equipo NUEVAS necesitan su módulo prendido (las que la cuenta ya tiene no: si apagó el
  # módulo, se queda apagado).
  def required_modules
    required = {}
    required['unit_sales'] = true if new_presets('unit_types').any?
    required['workshop'] = true if new_presets('equipment_types').any?
    required['surveys'] = true if new_presets('surveys').any? || CrmBuilder::SurveyForms.any?(@now, @plan)
    required['ai_agents'] = true if new_agents? # 2026-12-16: los agentes son del módulo «Agentes de IA»
    required[CrmBuilder::Appointments::MODULE] = true if CrmBuilder::Appointments.requires_module?(@now, @plan)
    required.merge(CrmBuilder::Extras.required_modules(@now, @plan))
  end

  # 2026-12-17: prender el módulo Taller también lo activa (Workshop::Setup). Si el módulo ya estaba prendido sin activar
  # (cuentas de antes), solo con algo que lo pida: workshop_setup o un tipo de equipo nuevo.
  def workshop_setup
    return [] unless sets_up_workshop?

    [{ 'area' => 'workshop_setup', 'action' => 'add', 'name' => Workshop::Setup::TYPE_NAME,
       'label' => "Activar el taller: «#{Workshop::Setup::TYPE_NAME}» con sus etapas y «#{Workshop::Setup::LABOR}» en el Catálogo" }]
  end

  def sets_up_workshop?
    on_now = @now['modules'].to_h['workshop'] == true
    return false if @now.dig('workshop', 'active') || !wanted_modules.fetch('workshop', on_now)

    !on_now || @plan['workshop_setup'] == true || new_presets('equipment_types').any?
  end

  def new_presets(key) = Array(@plan[key]) - @now[key].to_a

  def new_agents?
    have = @now['agents'].to_a.map { |a| a['name'].to_s.downcase }
    Array(@plan['agents']).any? { |a| have.exclude?(a['name'].to_s.downcase) }
  end

  def case_types
    have = @now['case_types'].to_a.map { |t| t['name'].downcase }
    Array(@plan['case_types']).filter_map do |type|
      next keep('case_types', type['name']) if have.include?(type['name'].downcase)
      next if sets_up_workshop? && type['name'].casecmp?(Workshop::Setup::TYPE_NAME) # ese lo crea el taller, con sus etapas

      { 'area' => 'case_types', 'action' => 'add', 'name' => type['name'], 'case_class' => type['case_class'],
        'stages' => type['stages'], 'label' => "Tipo de caso «#{type['name']}»: #{type['stages'].join(' → ')}" }
    end
  end

  def reasons
    %w[won lost].flat_map do |outcome|
      have = @now.dig('reasons', outcome).to_a.map(&:downcase)
      word = outcome == 'won' ? 'ganó' : 'perdió'
      @plan.dig('reasons', outcome).to_a.filter_map do |label|
        next keep('reasons', label) if have.include?(label.downcase)

        { 'area' => 'reasons', 'action' => 'add', 'outcome' => outcome, 'name' => label, 'label' => "Motivo por el que se #{word}: «#{label}»" }
      end
    end
  end

  def task_outcomes
    have = @now['task_outcomes'].to_a.map(&:downcase)
    Array(@plan['task_outcomes']).filter_map do |label|
      next keep('task_outcomes', label) if have.include?(label.downcase)

      { 'area' => 'task_outcomes', 'action' => 'add', 'name' => label, 'label' => "Resultado de tarea «#{label}»" }
    end
  end

  def type_presets(key, presets, _module_key)
    Array(@plan[key]).filter_map do |preset|
      row = presets.find(preset)
      next keep(key, row['plural'] || row['name']) if @now[key].to_a.include?(preset)

      word = PRESET_WORDS.fetch(key, 'Tipo de equipo')
      { 'area' => key, 'action' => 'add', 'key' => preset, 'label' => "#{word} «#{row['plural'] || row['name']}»" }
    end
  end

  # Tipos de cita (Plan-Agenda-Citas): los de un nombre que ya tiene se quedan como están.
  def appointment_types
    fresh = CrmBuilder::Appointments.fresh(@now, @plan)
    Array(@plan['appointment_types']).filter_map do |row|
      next keep('appointment_types', row['name']) unless fresh.include?(row)

      row.merge('area' => 'appointment_types', 'action' => 'add', 'label' => CrmBuilder::Appointments.label(row))
    end
  end

  def agents
    have = @now['agents'].to_a.map { |a| a['name'].downcase }
    Array(@plan['agents']).filter_map do |agent|
      next keep('agents', agent['name']) if have.include?(agent['name'].downcase)

      kind = agent['kind'] == 'prospects' ? 'Atención a prospectos' : 'Atención a clientes'
      agent.merge('area' => 'agents', 'action' => 'add', 'label' => "Agente «#{agent['name']}» (#{kind}), apagado hasta que elijas su bandeja")
    end
  end

  def working_hours
    hours = @plan['working_hours']
    without = @now.dig('inboxes', 'total').to_i - @now.dig('inboxes', 'with_hours').to_i
    return [] unless hours && without.positive?

    days = hours['days'].map { |d| DAY_NAMES[d] }.join(', ')
    [{ 'area' => 'working_hours', 'action' => 'set', 'hours' => hours,
       'label' => "Horario #{days} de #{hours['open']} a #{hours['close']} en #{without} bandeja(s) sin horario" }]
  end

  def escalation
    times = @plan['escalation']
    without = @now.dig('inboxes', 'without_escalation').to_i
    return [] unless times && without.positive?

    [{ 'area' => 'escalation', 'action' => 'set', 'times' => times,
       'label' => "Escalamiento en #{without} bandeja(s): aviso al responsable a los #{times['level1_minutes']} min y se te " \
                  "escala a los #{times['level2_minutes']} min (si no eres de la bandeja, a un administrador de ella)" }]
  end

  # 2026-12-09: el tono de «Cómo habla tu empresa» (los agentes lo toman por omisión).
  def company_tone
    tone = @plan['company_tone']
    return [] if tone.blank?
    return keep('company_tone', "Tono #{TONE_WORDS[tone]}") || [] if tone == @now['company_tone']

    [{ 'area' => 'company_tone', 'action' => 'set', 'tone' => tone,
       'label' => "Tono de la empresa: #{TONE_WORDS[tone]} (lo toman tus agentes de IA)" }]
  end

  # 2026-12-09: las «Indicaciones del formato» de los mensajes de sus agentes.
  def format_notes
    notes = @plan['format_notes']
    return [] if notes.blank? || notes == @now['format_notes']

    [{ 'area' => 'format_notes', 'action' => 'set', 'notes' => notes,
       'label' => "Formato de los mensajes de tus agentes: «#{notes.truncate(80)}»" }]
  end

  def keep(area, name)
    @kept << { 'area' => area, 'label' => name }
    nil
  end
end

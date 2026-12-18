# frozen_string_literal: true

# Plan-Constructor-CRM K3 — «Deshacer la última construcción»: regresa lo que hizo CrmBuilder::Apply. Lo que ya se usó no
# se borra (se desactiva o se retira) para no perder nada: un tipo de caso con casos se retira, un motivo usado se
# desactiva y un tipo de unidad o de equipo con registros se desactiva. Los agentes siempre se archivan.
#
#   CrmBuilder::Undo.new(blueprint).call → { 'undone' => [...], 'kept' => [...] }
class CrmBuilder::Undo
  def initialize(blueprint)
    @blueprint = blueprint
    @account = blueprint.account
    @result = blueprint.result.to_h
    @report = { 'undone' => [], 'kept' => [] }
  end

  def call
    ActiveRecord::Base.transaction do
      # Primero el ejemplo y las piezas de catálogo: así su caso no deja «con casos» al tipo que se creó.
      catalog_pieces
      modules
      case_types
      workshop_labor
      outcomes(@account.case_outcome_reasons, @result['reason_ids'], :case_tickets, 'motivo')
      outcomes(@account.task_outcomes, @result['task_outcome_ids'], nil, 'resultado de tarea')
      types(UnitType, @result['unit_type_ids'], :inventory_units, 'tipo de unidad')
      types(EquipmentType, @result['equipment_type_ids'], :customer_assets, 'tipo de equipo')
      types(Survey, @result['survey_ids'], :survey_responses, 'encuesta')
      types(AppointmentType, @result['appointment_type_ids'], :case_meetings, 'tipo de cita')
      agents
      account_wide
      @blueprint.update!(status: 'undone', result: @result.merge('undo' => @report))
    end
    @report
  end

  private

  # El ejemplo, las piezas de catálogo y las encuestas con preguntas propias.
  def catalog_pieces
    CrmBuilder::ExtrasUndo.undo!(@account, @result['extras'], @result['example'], @report)
    CrmBuilder::SurveyForms.undo!(@account, @result['survey_forms'], @report)
  end

  def modules
    access = Kontrolya::Modules.new(@account)
    @result['modules'].to_h.each do |key, before|
      access.set_enabled!(key, before)
      @report['undone'] << "módulo #{Kontrolya::Modules::CATALOG.dig(key, 'name')}"
    rescue ArgumentError
      @report['kept'] << "módulo #{key}"
    end
  end

  def case_types
    @account.case_types.where(id: @result['case_type_ids']).find_each do |type|
      if type.case_tickets.exists?
        type.update!(retired_at: Time.current)
        @report['kept'] << "tipo de caso «#{type.name}» (ya tiene casos: se retiró)"
      else
        type.destroy!
        @report['undone'] << "tipo de caso «#{type.name}»"
      end
    end
  end

  # «Mano de obra (hora)» que dejó el taller al activarse; si ya se cotizó con ella, se desactiva.
  def workshop_labor
    item = @account.catalog_items.find_by(id: @result['workshop_labor_id'])
    CrmBuilder::ExtrasUndo.undo_record(item, "«#{item.name}» del Catálogo", @report) if item
  end

  def outcomes(scope, ids, used_by, word)
    scope.where(id: ids).find_each do |row|
      if used_by && row.public_send(used_by).exists?
        row.update!(active: false)
        @report['kept'] << "#{word} «#{row.label}» (ya se usó: se desactivó)"
      else
        row.destroy!
        @report['undone'] << "#{word} «#{row.label}»"
      end
    end
  end

  def types(model, ids, used_by, word)
    model.where(account_id: @account.id, id: ids).find_each do |type|
      if type.public_send(used_by).exists?
        type.update!(active: false)
        @report['kept'] << "#{word} «#{type.name}» (ya tiene registros: se desactivó)"
      else
        type.destroy!
        @report['undone'] << "#{word} «#{type.name}»"
      end
    end
  end

  # Los agentes se archivan (no se borran: guardan sus versiones y, si ya atendió, sus pláticas).
  def agents
    TrackingTemplate.where(account_id: @account.id, id: @result['agent_ids']).find_each do |agent|
      agent.update!(attending: false, archived_at: Time.current)
      @report['undone'] << "agente «#{agent.name}» (archivado)"
    end
  end

  def working_hours
    Array(@result['inbox_hours']).each do |row|
      inbox = @account.inboxes.find_by(id: row['inbox_id'])
      next unless inbox

      inbox.update_working_hours(row['before'])
      inbox.update!(working_hours_enabled: false)
      @report['undone'] << "horario de «#{inbox.name}»"
    end
  end

  # Lo de toda la cuenta: horario, escalamiento, tono y formato de los mensajes.
  def account_wide
    working_hours
    escalation
    company_tone
    format_notes
  end

  def company_tone
    return unless @result.key?('company_tone_before')

    AgentBase::CompanyVoice.update!(@account, AgentBase::CompanyVoice.get(@account).merge('tone' => @result['company_tone_before']))
    @report['undone'] << 'tono de la empresa'
  end

  def format_notes
    return unless @result.key?('format_notes_before')

    AgentBase::MessageFormat.update!(@account, AgentBase::MessageFormat.get(@account).merge('notes' => @result['format_notes_before']))
    @report['undone'] << 'formato de los mensajes'
  end

  def escalation
    Array(@result['inbox_escalation']).each do |row|
      inbox = @account.inboxes.find_by(id: row['inbox_id'])
      next unless inbox

      inbox.update!(auto_assignment_config: inbox.auto_assignment_config.to_h.merge('escalation' => row['before']))
      @report['undone'] << "escalamiento de «#{inbox.name}»"
    end
  end
end

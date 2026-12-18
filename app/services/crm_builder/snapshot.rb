# frozen_string_literal: true

# Plan-Constructor-CRM K1 — cómo está hoy la cuenta, con la misma forma del plano (CrmBuilder::Plan): con esto Dali sabe
# qué ya tiene (para remodelar) y el antes y el después sale de comparar (CrmBuilder::Diff).
class CrmBuilder::Snapshot
  def initialize(account)
    @account = account
  end

  def call
    { 'modules' => modules, 'case_types' => case_types, 'reasons' => reasons, 'task_outcomes' => task_outcomes,
      'unit_types' => presets(UnitType), 'equipment_types' => presets(EquipmentType), 'surveys' => presets(Survey), 'agents' => agents,
      'appointment_types' => CrmBuilder::Appointments.snapshot(@account), 'inboxes' => inboxes,
      'workshop' => Workshop::Setup.status(@account),
      'company_tone' => AgentBase::CompanyVoice.get(@account)['tone'].presence,
      'format_notes' => AgentBase::MessageFormat.get(@account)['notes'].presence }
      .merge(CrmBuilder::Extras.snapshot(@account))
      .merge(CrmBuilder::SurveyForms::KEY => CrmBuilder::SurveyForms.snapshot(@account))
  end

  private

  def modules
    access = Kontrolya::Modules.new(@account)
    Kontrolya::Modules.keys.index_with { |key| access.open?(key) }
  end

  # Los tipos activos con sus etapas abiertas (las de resultado no cuentan: van solas).
  def case_types
    @account.case_types.where(retired_at: nil).includes(:case_type_columns).order(:position, :id).map do |type|
      stages = type.case_type_columns.sort_by(&:position).select { |c| c.outcome.nil? }.map(&:label)
      { 'name' => type.name, 'case_class' => type.case_class, 'stages' => stages }
    end
  end

  def reasons
    scope = @account.case_outcome_reasons.where(active: true).order(:position, :id)
    { 'won' => scope.outcome_won.pluck(:label), 'lost' => scope.outcome_lost.pluck(:label) }
  end

  def task_outcomes = @account.task_outcomes.where(active: true, purpose: :report).order(:position, :id).pluck(:label)

  def presets(model) = model.where(account_id: @account.id).where.not(preset: nil).pluck(:preset).uniq

  def agents
    TrackingTemplate.where(account_id: @account.id, agent_function: CrmBuilder::Plan::AGENT_KINDS, archived_at: nil)
                    .order(:id).map { |t| { 'kind' => t.agent_function, 'name' => t.name, 'enabled' => t.attending == true } }
  end

  def inboxes
    list = @account.inboxes.to_a
    # Escalamiento: las que atienden clientes y tienen a alguien a quien escalar.
    outside = list.reject { |inbox| inbox.channel_type == 'Channel::Internal' || inbox.inbox_members.none? }
    { 'total' => list.size, 'with_hours' => list.count(&:working_hours_enabled),
      'without_escalation' => outside.count { |inbox| !Conversations::Escalation::Settings.for(inbox)['enabled'] } }
  end
end

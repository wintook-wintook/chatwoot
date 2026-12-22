# Agente de soporte · F5: qué agentes IA atienden una bandeja.
#   Support::AiAttendance.new(account).agents_for(inbox) → [[TrackingTemplate, 'la atiende' | 'se asigna con una automatización'], …]
# 2.0: el agente prendido que atiende la bandeja (attending + attend_inbox_ids, como Motor2::InboxRouter).
# 1.0: las automatizaciones activas con la acción «asignar seguimiento» (ActionService#assign_tracking_template) cuya
# condición de bandeja la incluye; sin condición de bandeja, valen para todas.
class Support::AiAttendance
  ATTENDS = 'la atiende'.freeze
  AUTOMATION = 'se asigna con una automatización'.freeze

  def initialize(account)
    @account = account
  end

  def agents_for(inbox)
    attending(inbox) + by_automation(inbox)
  end

  private

  def attending(inbox)
    TrackingTemplate.where(account_id: @account.id, engine: Motor2::ENGINE, attending: true, archived_at: nil)
                    .where(':id = ANY(attend_inbox_ids)', id: inbox.id).order(:id).map { |template| [template, ATTENDS] }
  end

  def by_automation(inbox)
    ids = rules.select { |rule| covers?(rule, inbox) }.flat_map { |rule| template_ids(rule) }
    @account.tracking_templates.where(id: ids, archived_at: nil).map { |template| [template, AUTOMATION] }
  end

  def rules
    @rules ||= @account.automation_rules.where(active: true).where('actions::text LIKE ?', '%assign_tracking_template%').to_a
  end

  def covers?(rule, inbox)
    conditions = Array(rule.conditions).select { |condition| condition['attribute_key'] == 'inbox_id' }
    return true if conditions.empty?

    conditions.any? { |condition| condition_covers?(condition, inbox.id) }
  end

  def condition_covers?(condition, inbox_id)
    listed = Array(condition['values']).map { |value| value.is_a?(Hash) ? value['id'] : value }.map(&:to_i).include?(inbox_id)
    condition['filter_operator'] == 'not_equal_to' ? !listed : listed
  end

  def template_ids(rule)
    Array(rule.actions).select { |action| action['action_name'] == 'assign_tracking_template' }
                       .flat_map { |action| Array(action['action_params']) }.map(&:to_i)
  end
end

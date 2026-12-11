# frozen_string_literal: true

# Escalamiento por bandeja (2026-12-08): Ajustes › Bandejas › (la bandeja) › «Escalamiento». Vive en
# inboxes.auto_assignment_config['escalation'] (sin migración). Apagado por omisión.
#   enabled         prendido
#   level1_minutes  nivel 1 — aviso al responsable (sin responsable: a los de la bandeja)
#   level2_minutes  nivel 2 — escalar a target (persona o equipo); reassign: además se le asigna
#   enabled_at      cuándo se prendió (lo pone save): solo se escala lo que empezó a esperar después, para no avisar de
#                   golpe de todas las conversaciones viejas
# Los tiempos de omisión van por canal: correo 4 h / 24 h; los demás 15 / 45 min. Cuentan en horario laboral si la
# bandeja lo tiene (Conversations::Escalation::WorkingTime).
module Conversations::Escalation::Settings
  KEYS = %w[enabled level1_minutes level2_minutes target_type target_id reassign].freeze
  TARGET_TYPES = %w[user team].freeze
  MAX_MINUTES = 7 * 24 * 60

  module_function

  def defaults(inbox)
    email = inbox.channel_type == 'Channel::Email'
    { 'enabled' => false, 'level1_minutes' => email ? 240 : 15, 'level2_minutes' => email ? 1440 : 45,
      'target_type' => 'user', 'target_id' => nil, 'reassign' => true }
  end

  # ¿La bandeja tiene escalamiento prendido? Entonces el plazo del agente o de la campaña al pasarlo a una persona no
  # corre (Motor2::AttendClock, TrackingCampaigns::HandOff, HandoffSweepJob): avisa y escala solo la bandeja (2026-12-09).
  def on?(inbox) = inbox.present? && self.for(inbox)['enabled'] == true

  def for(inbox)
    defaults(inbox).merge(inbox.auto_assignment_config.to_h['escalation'].to_h.slice(*KEYS, 'enabled_at'))
  end

  # nil si se guardó; si no, el texto del error.
  def save(inbox, attrs)
    before = self.for(inbox)
    config = before.merge(clean(attrs))
    error = problem(inbox, config)
    return error if error

    config['enabled_at'] = Time.current.utc.iso8601 if config['enabled'] && !before['enabled']

    inbox.update!(auto_assignment_config: inbox.auto_assignment_config.to_h.merge('escalation' => config))
    nil
  end

  def clean(attrs)
    attrs = attrs.to_h.stringify_keys.slice(*KEYS)
    attrs['enabled'] = ActiveModel::Type::Boolean.new.cast(attrs['enabled']) if attrs.key?('enabled')
    attrs['reassign'] = ActiveModel::Type::Boolean.new.cast(attrs['reassign']) if attrs.key?('reassign')
    %w[level1_minutes level2_minutes].each { |k| attrs[k] = attrs[k].to_i if attrs.key?(k) }
    attrs['target_id'] = attrs['target_id'].presence&.to_i if attrs.key?('target_id')
    attrs
  end

  def problem(inbox, config)
    times_problem(config) || target_choice_problem(inbox, config)
  end

  def times_problem(config)
    one, two = config.values_at('level1_minutes', 'level2_minutes')
    return 'Los tiempos van de 1 minuto a 7 días.' unless [one, two].all? { |m| m.between?(1, MAX_MINUTES) }

    'El nivel 2 tiene que ser después del nivel 1.' unless two > one
  end

  def target_choice_problem(inbox, config)
    return 'Elige si lo escalado va a una persona o a un equipo.' unless TARGET_TYPES.include?(config['target_type'])
    return if !config['enabled'] && config['target_id'].nil?
    return 'Elige quién atiende lo escalado.' if config['target_id'].nil?

    target_problem(inbox, config)
  end

  def target_problem(inbox, config)
    if config['target_type'] == 'team'
      'Ese equipo no existe.' unless inbox.account.teams.exists?(id: config['target_id'])
    else
      'Esa persona no es de esta bandeja: agrégala en «Agentes» para que pueda ver la conversación.' unless
        inbox.inbox_members.exists?(user_id: config['target_id'])
    end
  end

  def enabled_inboxes
    Inbox.where("auto_assignment_config -> 'escalation' ->> 'enabled' = 'true'")
  end
end

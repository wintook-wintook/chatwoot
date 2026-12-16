# frozen_string_literal: true

# Campañas — «Reglas de envío» de una bandeja (2026-12-15): las buenas prácticas de envío se deciden una vez por canal,
# en Ajustes › Bandejas › (la bandeja) › «Reglas de envío», y cada campaña NUEVA de esa bandeja nace con ellas (en la
# pantalla al elegir la bandeja; las que arman Dali o el Constructor, al guardarse). En la campaña se pueden cambiar
# solo para ella con «Ver todos los ajustes». Las campañas que ya existían se quedan con lo que tenían.
# Vive en inboxes.auto_assignment_config['campaign_rules'] (sin migración), como el escalamiento.
#   rest_days          descanso: no escribirle si otra campaña le ESCRIBIÓ hace menos de N días (0 = sin descanso)
#   rest_all_channels  el descanso cuenta también las campañas de otros canales (de inicio, solo las de este canal)
#   rest_exempt        tipos de campaña sin descanso (de inicio Comunicar, Invitar y Recordar)
#   working_hours      solo en horario hábil
#   daily_cap          tope de mensajes por día por campaña (nil = sin tope)
#   warmup             correo: calentar el dominio (el tope arranca en 50 y se duplica cada día)
module TrackingCampaigns::SendRules
  KEYS = %w[rest_days rest_all_channels rest_exempt working_hours daily_cap warmup].freeze
  KINDS = TrackingCampaigns::CampaignKit::CHOOSABLE
  CHANNELS = %w[Channel::Whatsapp Channel::Email].freeze

  module_function

  def defaults(_inbox = nil)
    { 'rest_days' => 7, 'rest_all_channels' => false, 'rest_exempt' => %w[communicate invite renew], 'working_hours' => true,
      'daily_cap' => nil, 'warmup' => false }
  end

  def applies?(inbox) = inbox.present? && CHANNELS.include?(inbox.channel_type)

  def for(inbox)
    return defaults unless inbox

    defaults(inbox).merge(inbox.auto_assignment_config.to_h['campaign_rules'].to_h.slice(*KEYS))
  end

  def save(inbox, attrs)
    rules = self.for(inbox).merge(clean(attrs, inbox))
    inbox.update!(auto_assignment_config: inbox.auto_assignment_config.to_h.merge('campaign_rules' => rules))
    rules
  end

  CLEANERS = {
    'rest_days' => ->(v) { v.to_i.clamp(0, 90) },
    'rest_all_channels' => ->(v) { flag(v) }, 'working_hours' => ->(v) { flag(v) }, 'warmup' => ->(v) { flag(v) },
    'rest_exempt' => ->(v) { Array(v).map(&:to_s) & KINDS },
    'daily_cap' => ->(v) { v.presence&.to_i&.clamp(1, 10_000) }
  }.freeze

  def clean(attrs, inbox)
    attrs = attrs.to_h.stringify_keys.slice(*KEYS).to_h { |key, value| [key, CLEANERS.fetch(key).call(value)] }
    attrs['warmup'] = false unless inbox.channel_type == 'Channel::Email' # calentar es solo de correo
    attrs
  end

  def flag(value) = ActiveModel::Type::Boolean.new.cast(value) || false

  # Lo que una campaña de ese tipo toma de la bandeja (los mismos nombres que la campaña: brief y columnas).
  def campaign_values(inbox, kind)
    rules = self.for(inbox)
    rest = Array(rules['rest_exempt']).include?(kind.to_s) ? 0 : rules['rest_days'].to_i
    email = inbox&.channel_type == 'Channel::Email'
    { 'rest_days' => rest, 'rest_all_channels' => rules['rest_all_channels'] == true, 'respect_working_hours' => rules['working_hours'] != false,
      'daily_cap' => rules['daily_cap'], 'warmup' => email && rules['warmup'] == true && rules['daily_cap'].present? }
  end

  # Campaña nueva sin valores propios (Dali, el Constructor): los de su bandeja. Devuelve [brief, columnas].
  def fill(brief, attributes, inbox, explicit)
    return [brief, attributes] unless applies?(inbox)

    values = campaign_values(inbox, brief['kind'])
    brief = brief.merge(values.slice('rest_days', 'rest_all_channels', 'warmup').except(*explicit))
    attributes = attributes.merge(respect_working_hours: values['respect_working_hours']) unless explicit.include?('respect_working_hours')
    attributes = attributes.merge(daily_cap: values['daily_cap']) unless explicit.include?('daily_cap')
    [brief, attributes]
  end

  # La línea de la revisión: lo que trae ESTA campaña.
  def summary(campaign)
    brief = campaign.brief.to_h
    days = brief['rest_days'].to_i
    parts = [if days.positive?
               "descanso de #{days} días#{brief['rest_all_channels'] ? ' (contando todos los canales)' : ' (solo este canal)'}"
             else
               'sin descanso'
             end]
    parts << (campaign.respect_working_hours ? 'en horario hábil' : 'a cualquier hora')
    parts << (campaign.daily_cap.present? ? "hasta #{campaign.daily_cap} al día" : 'sin tope por día')
    parts << 'calentando el dominio' if brief['warmup']
    parts.join(' · ')
  end
end

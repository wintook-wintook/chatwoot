# W2 (docs/dali_terceros_y_correo_plan.md §8): «Meta restringió tu cuenta el martes a las 10:05». Lo que avisó Meta de la cuenta de WhatsApp de una
# bandeja, en palabras (config/support/meta_notices.yml). Dice lo que pasó; cómo está ahora lo dice el Diagnóstico.
#   Support::MetaNotices.new(channel, zone:).findings → [Support::Finding]
class Support::MetaNotices
  TEXTS = YAML.safe_load(Rails.root.join('config/support/meta_notices.yml').read).freeze
  RECENT = 30.days
  SHOWN = 3
  WHERE = 'Administrador de WhatsApp de Meta (business.facebook.com)'.freeze

  def initialize(channel, zone: Time.zone)
    @channel = channel
    @zone = zone
  end

  def findings = notices.filter_map { |notice| finding(notice) }.first(SHOWN)

  private

  # De otro número de la misma cuenta no se dice nada.
  def notices
    waba = @channel.provider_config.to_h['business_account_id']
    return [] if waba.blank?

    WhatsappAccountNotice.where(waba_id: waba, occurred_at: RECENT.ago.., phone_number: [nil, @channel.phone_number.to_s.gsub(/\D/, '')])
                         .order(occurred_at: :desc).limit(20)
  end

  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  def finding(notice)
    return category(notice) if notice.field == 'template_category_update'

    text = TEXTS.dig(notice.field, notice.details.dig('ban_info', 'waba_ban_state') || notice.event)
    return if text.nil?

    build(notice, text['bad'], text['text'], detail_of(notice))
  end

  def build(notice, bad, text, detail)
    Support::Finding.new(code: "channel.whatsapp.meta_#{notice.field}", status: bad ? 'warn' : 'ok', title: "#{text} (#{at(notice.occurred_at)})",
                         detail: detail.presence, action: (bad ? 'Revisa en Meta qué pide para corregirlo.' : nil), where: (WHERE if bad))
  end

  def detail_of(notice)
    restrictions(notice.details['restriction_info']) || violation(notice) || name(notice)
  end

  def restrictions(list)
    return if list.blank?

    parts = Array.wrap(list).map do |item|
      what = TEXTS['restrictions'][item['restriction_type']] || item['restriction_type']
      item['expiration'].to_i.positive? ? "#{what} (hasta el #{at(Time.zone.at(item['expiration'].to_i))})" : what
    end
    "#{parts.join(' · ').upcase_first}."
  end

  def violation(notice)
    type = notice.details.dig('violation_info', 'violation_type')
    type && "Motivo según Meta: #{type.to_s.truncate(80)}."
  end

  def name(notice)
    return if notice.field != 'phone_number_name_update'

    reason = TEXTS['name_reasons'][notice.details['rejection_reason']]
    ["Nombre: «#{notice.details['requested_verified_name'].to_s.truncate(80)}».", ("Motivo: #{reason}." if reason)].compact.join(' ')
  end

  # correct_category: la va a cambiar; previous_category: ya la cambió. Cambia lo que cobra Meta.
  def category(notice)
    said = notice.details
    now = said['correct_category'] || said['new_category']
    verb = said['correct_category'] ? 'avisó que va a cambiar' : 'cambió'
    text = "Meta #{verb} la categoría de la plantilla «#{said['message_template_name']}» a #{now}"
    build(notice, false, text, 'La categoría cambia lo que cobra Meta por cada envío.')
  end
end

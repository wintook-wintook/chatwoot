# Soporte eficiente · Test del canal en el chat de Dali (docs/soporte_eficiente_plan.md; lo mueve Support::ChannelTester).
#   .offer(channel, account:, user:, grant:, zone:) → { error: } | { ask:, choices: } | { ask:, test: }
#   .json(test)     lo que pinta la tarjeta
#   .notice!(test)  lo que dice Dali al terminar, como otra respuesta de la plática
module PortalCommunity::ChannelTestCard
  SENT = %w[delivered accepted].freeze

  module_function

  def t(key, **) = I18n.t("portal_community.chat.channel_test.#{key}", **)

  def offer(channel, account:, user:, grant:, zone:)
    return { error: 'Solo un Administrador de la empresa puede hacer la prueba: que se la pida a él.' } unless grant.admin?

    step = PortalCommunity::ChannelDiagnosis.new(account: account, user: user, grant: grant, zone: zone).pick(channel)
    return step unless step[:inbox]

    inbox = step[:inbox]
    return { error: "La bandeja «#{inbox.name}» es de un tipo que no se puede probar desde aquí (depende de otra aplicación)." } \
      unless Support::ChannelTester.kind(inbox)

    test = Support::ChannelTester.prepare(inbox: inbox, user: user)
    { ask: t("offer_#{test.mode}", inbox: inbox.name, email: user.email), choices: [], test: test }
  end

  def json(test)
    { id: test.id, status: test.status, mode: test.mode, code: test.code, inbox_name: test.inbox.name,
      kind: Support::ChannelTester.kind(test.inbox), address: address(test.inbox), link: link(test), email: test.user.email,
      send_status: test.send_status, send_error: test.send_error, receive_status: test.receive_status, deadline: test.deadline&.to_i }
  end

  # A dónde escribe la persona.
  def address(inbox)
    channel = inbox.channel
    case Support::ChannelTester.kind(inbox)
    when 'email' then channel.email
    when 'whatsapp', 'sms' then channel.phone_number
    when 'telegram' then "@#{channel.bot_name}"
    when 'web' then channel.website_url
    else inbox.name
    end
  end

  def link(test)
    channel = test.inbox.channel
    case Support::ChannelTester.kind(test.inbox)
    when 'whatsapp' then "https://wa.me/#{channel.phone_number.to_s.gsub(/\D/, '')}?text=#{test.code}"
    when 'telegram' then "https://t.me/#{ERB::Util.url_encode(channel.bot_name)}"
    when 'facebook' then "https://m.me/#{channel.page_id}"
    end
  end

  def notice!(test)
    asked = test.chat_message
    asked.portal_chat.save_notice!(content: notice(test), choices: choices(test), support_account_id: test.account_id)
  end

  def notice(test)
    sent = t("sent_#{test.send_status}", error: test.send_error.to_s)
    received = t("received_#{test.receive_status}")
    lines = test.mode == 'send_first' ? [sent, received] : [received, sent]
    "#{t(:title, inbox: test.inbox.name)}\n\n#{lines.map { |line| "- #{line}" }.join("\n")}\n\n#{conclusion(test)}"
  end

  def conclusion(test)
    return t(:go_deeper) unless test.receive_status == 'received' && SENT.include?(test.send_status)

    # En «send_first» contestó el correo: le llegó.
    test.send_status == 'delivered' || test.mode == 'send_first' ? t(:all_good) : t(:check_reply)
  end

  def choices(test)
    name = test.inbox.name
    list = []
    list << t(:choice_not_received, inbox: name) if test.receive_status == 'missed'
    list << t(:choice_not_sent, inbox: name) if %w[failed unconfirmed].include?(test.send_status)
    return list if list.any? || test.mode == 'send_first' || test.send_status != 'accepted'

    [t(:choice_got_it), t(:choice_not_sent, inbox: name)]
  end
end

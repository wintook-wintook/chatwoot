# frozen_string_literal: true

# Tablero de control — el aviso de un indicador que se puso en amarillo o rojo: campanita + toast (Notification
# control_board_alert, actor: el indicador). Abre el tablero en ese indicador. El parte por WhatsApp es BI3.
module Bi::Controls::Notifier
  module_function

  def call(indicator, users, color:, text:, intervention: nil)
    meta = { 'title' => indicator.title, 'color' => color, 'text' => text.to_s.first(400),
             'dashboard_id' => indicator.bi_dashboard_id, 'intervention_id' => intervention&.id }.compact
    users.each do |user|
      NotificationBuilder.new(notification_type: 'control_board_alert', user: user, account: indicator.account,
                              primary_actor: indicator, secondary_actor: nil, meta: meta).perform
    rescue StandardError => e
      Rails.logger.warn("[Bi::Controls::Notifier] #{indicator.id} → #{user.id}: #{e.class}: #{e.message}")
    end
  end

  def title(meta)
    I18n.t("notifications.notification_title.control_board_alert_#{meta&.dig('color') == 'red' ? 'red' : 'yellow'}",
           title: meta&.dig('title').to_s)
  end

  def body(meta) = meta&.dig('text').to_s
end

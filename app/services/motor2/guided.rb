# frozen_string_literal: true

# Motor 2.0 — «Plática guiada» (2026-12-09, Motor2::Skills::Conversation): prendida para todos los agentes listos. La
# cuenta la puede apagar en Ajustes › Tu empresa › Cómo habla tu empresa (account.custom_attributes['motor2_guided']).
module Motor2::Guided
  KEY = 'motor2_guided'

  module_function

  def on?(account) = account.custom_attributes.to_h[KEY] != false

  def set!(account, value)
    account.custom_attributes = account.custom_attributes.to_h.merge(KEY => ActiveModel::Type::Boolean.new.cast(value) != false)
    account.save!
  end
end

# Fallas conocidas · K3: entrega un aviso de «ya quedó corregido». Uno por persona: si uno falla, los demás salen. Se puede reintentar
# (Support::FaultDelivery no entrega dos veces).
class Support::FaultNoticeJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(notice) = Support::FaultDelivery.new(notice).call
end

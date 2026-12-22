# Agente de soporte · capa ③ (docs/agente_soporte_plan.md F1, D9): un error que le salió en pantalla a un usuario.
# Lo guarda Support::ErrorEvents (desde SupportErrorCapture); lo lee Support::Checks::ScreenErrors; se borra a los
# RETENTION días (Support::ErrorEventsCleanupJob). Nunca guarda lo que se envió: solo qué falló y por qué.
class SupportErrorEvent < ApplicationRecord
  RETENTION = 14.days

  belongs_to :account
  belongs_to :user

  scope :since, ->(time) { where('last_at >= ?', time) }
end

# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-OBLIG — la obligación de un cliente en un mes (period 'YYYY-MM' = el mes en que
# vence): pendiente, hecha o no aplica. «Vencida» no se guarda: es pendiente con la fecha pasada.
class ClientObligation < ApplicationRecord
  STATUSES = %w[pending done not_applicable].freeze

  belongs_to :account
  belongs_to :obligation_assignment
  belongs_to :obligation_type
  belongs_to :done_by, class_name: 'User', optional: true
  belongs_to :reminder_task, class_name: 'CaseTask', optional: true

  validates :status, inclusion: { in: STATUSES }
  validates :period, format: { with: /\A\d{4}-\d{2}\z/ }

  scope :pending, -> { where(status: 'pending') }

  def state(today = Date.current)
    status == 'pending' && due_on < today ? 'overdue' : status
  end

  # Hecha o no aplica: queda quién y cuándo, y su recordatorio se da por terminado.
  def mark!(new_status, user, note: nil)
    attrs = { status: new_status, done_at: new_status == 'pending' ? nil : Time.current, done_by: new_status == 'pending' ? nil : user }
    attrs[:note] = note.presence unless note.nil?
    update!(attrs)
    reminder_task.update!(status: :done) if new_status != 'pending' && reminder_task&.pending?
  end
end

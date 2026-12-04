# Plan-Servicio-Taller-Equipos — lo de una orden de taller (tipo de caso con «taller», CaseType#workshop?): su hoja de
# recepción, sus refacciones pedidas, las lecturas del medidor tomadas en ella, la fecha promesa (due_at) y la garantía
# que deja al entregarse (metadata['warranty']).
module WorkshopOrder
  extend ActiveSupport::Concern

  included do
    has_one :equipment_reception, dependent: :destroy
    has_many :part_orders, dependent: :destroy
    has_many :equipment_readings, dependent: :nullify
    # El estado y la etapa se guardan por separado en la misma transacción: se recuerda que cambió el estado (en el
    # commit solo se ve el último guardado).
    after_update -> { @workshop_status_changed = true }, if: :saved_change_to_status?
    after_commit :workshop_status_changed, on: :update
  end

  private

  def workshop_status_changed
    return unless @workshop_status_changed

    @workshop_status_changed = false
    Workshop::Flow.status_changed(self) if workshop?
  end

  public

  def workshop? = case_type&.workshop? || false

  def promised_at = due_at

  def promise_overdue? = due_at.present? && due_at < Time.current && !status.in?(%w[resolved closed cancelled])

  # { 'months' => 3, 'usage' => 5000, 'until_on' => '2027-02-28', 'until_usage' => 125000 } o nil.
  def warranty = metadata.to_h['warranty'].presence

  # El caso de garantía del que viene este (el equipo regresó por lo mismo dentro de la garantía).
  def warranty_of_id = metadata.to_h['warranty_of'].presence
end

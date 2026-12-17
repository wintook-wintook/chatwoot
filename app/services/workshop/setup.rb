# Plan-Servicio-Taller-Equipos T0 — «Activar taller» (Catálogos › Tipos de equipo): deja la cuenta lista para recibir
# equipos sin configurar a mano:
#   · el tipo de caso «Servicio en taller» (Orden de trabajo, en oficina, con «taller» y garantía de 3 meses) con las
#     etapas del taller (STAGES, cubren los 13 estados);
#   · las plantillas de equipo que pidió (Workshop::Presets) si aún no hay uno igual;
#   · «Mano de obra (hora)» en el Catálogo, para cotizar horas × tarifa.
# Se puede repetir: no duplica lo que ya existe. Desde 2026-12-17 también se activa solo al prender el módulo Taller
# (Ajustes › Tu empresa › Módulos y el Constructor); las plantillas siempre las elige una persona.
#
#   Workshop::Setup.new(account, presets: %w[vehicle]).call → { case_type:, created_types: [...], labor: catalog_item,
#                                                                 activated: true | false, labor_created: true | false }
class Workshop::Setup
  TYPE_NAME = 'Servicio en taller'.freeze
  SPARE_NAME = "#{TYPE_NAME} (taller)".freeze
  STAGES = [
    { label: 'Recibido', color: '#64748b', statuses: %w[open classified] },
    { label: 'En diagnóstico', color: '#3b82f6', statuses: %w[assigned in_diagnosis] },
    { label: 'Esperando autorización', color: '#f59e0b', statuses: %w[waiting_on_customer] },
    { label: 'Esperando refacción', color: '#f97316', statuses: %w[waiting_on_third_party waiting_on_internal] },
    { label: 'En reparación', color: '#0d9488', statuses: %w[in_progress escalated] },
    { label: 'Control de calidad', color: '#8b5cf6', statuses: %w[validating] },
    { label: 'Listo para entregar', color: '#10b981', statuses: %w[resolved] },
    { label: 'Entregado', color: '#475569', statuses: %w[closed] },
    { label: 'Cancelado', color: '#94a3b8', statuses: %w[cancelled] }
  ].freeze
  # El reporte no sale solo al terminar: el aviso «listo para entregar» ya lleva la liga del portal con el reporte.
  SETTINGS = { 'workshop' => true, 'on_site_default' => false, 'warranty_months' => 3, 'report_delivery' => 'manual' }.freeze
  LABOR = 'Mano de obra (hora)'.freeze

  def initialize(account, presets: [])
    @account = account
    @presets = Array(presets).map(&:to_s)
  end

  def call
    ActiveRecord::Base.transaction do
      activated = self.class.case_type_for(@account).nil?
      type = case_type
      labor = labor_item
      { case_type: type, created_types: create_presets, labor: labor, activated: activated, labor_created: labor.previously_new_record? }
    end
  end

  # El tipo de caso de taller de la cuenta (el primero activo con «taller»), o nil.
  def self.case_type_for(account)
    account.case_types.where(case_class: :work_order, retired_at: nil).order(:position, :id).find(&:workshop?)
  end

  # Taller en uso: la capacidad «Taller» prendida (Ajustes › Tu empresa) y su tipo de caso creado.
  def self.active?(account)
    account.capability?(:workshop) && case_type_for(account).present?
  end

  # Cómo va el taller: si ya tiene su tipo de caso y cuántos tipos de equipo activos hay (sin uno no se puede recibir).
  def self.status(account)
    { 'active' => case_type_for(account).present?, 'equipment_types' => EquipmentType.where(account_id: account.id, active: true).count }
  end

  private

  def case_type
    self.class.case_type_for(@account) || reopen_case_type || create_case_type
  end

  # El que se retiró al deshacer una construcción (tenía órdenes): se vuelve a usar en lugar de crear otro igual.
  def reopen_case_type
    type = @account.case_types.where(case_class: :work_order, name: [TYPE_NAME, SPARE_NAME]).where.not(retired_at: nil).order(:id).find(&:workshop?)
    return if type.nil? || name_taken?(type.name)

    type.tap { |t| t.update!(retired_at: nil) }
  end

  def create_case_type
    type = @account.case_types.create!(name: unique_name, case_class: :work_order, color: '#0d9488', prefix: 'TLL',
                                       position: @account.case_types.maximum(:position).to_i + 1, field_settings: SETTINGS)
    columns = STAGES.each_with_index.map { |stage, i| stage.merge(position: i) }
    type.case_type_columns.destroy_all
    columns.each { |col| type.case_type_columns.create!(col.merge(account: @account)) }
    type
  end

  def unique_name
    taken = @account.case_types.pluck(:name).map(&:downcase)
    taken.include?(TYPE_NAME.downcase) ? SPARE_NAME : TYPE_NAME
  end

  def name_taken?(name) = @account.case_types.active.exists?(['LOWER(name) = ?', name.downcase])

  def create_presets
    have = equipment_types.pluck(:preset, :name)
    @presets.filter_map do |key|
      preset = Workshop::Presets.find(key)
      next if preset.nil? || have.any? { |(p, n)| p == key || n.casecmp?(preset['name']) }

      equipment_types.create!(preset.merge('position' => equipment_types.maximum(:position).to_i + 1))
    end
  end

  def equipment_types = EquipmentType.where(account: @account)

  def labor_item
    @account.catalog_items.find_by('LOWER(name) = ?', LABOR.downcase) ||
      @account.catalog_items.create!(name: LABOR, kind: :service, unit: 'hora', price: 0, active: true)
  end
end

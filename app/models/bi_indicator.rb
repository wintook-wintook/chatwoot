# frozen_string_literal: true

# Tablero de control — un indicador: LA pieza central (Plan-Informes-BI). De él salen la vista del dashboard, la del
# celular, los avisos y lo que contesta Dali. No guarda la gráfica: la vista se genera (Bi::Board::Layout). Del acomodo
# guarda el orden (position), si va en «Lo principal» (pinned), su sección propia (section, una key de
# bi_dashboards.sections; nil = por área) y su tamaño (size: small · medium · large).
#
#   spec            el pedido a Bi::Query: { 'metric' =>, 'period' =>, 'compare' =>, 'filters' => {} }
#   companion_spec  otro pedido para verlo en pareja (p. ej. ventas y utilidad en la misma gráfica)
#   kind            metric (un número) · list (la lista del «quién»)
#   control         la regla del semáforo (Bi::Controls::Evaluate); sin control es informativo (gris)
#   state           learning (las primeras semanas: sin rojos falsos ni avisos) · active · informative
#   last_*          lo último que vio Bi::Controls::RunJob
class BiIndicator < ApplicationRecord
  KINDS = %w[metric list].freeze
  STATES = %w[learning active informative].freeze
  LEARNING_DAYS = 14
  SIZES = %w[small medium large].freeze

  belongs_to :account
  belongs_to :bi_dashboard, inverse_of: :bi_indicators
  has_many :bi_indicator_checks, dependent: :delete_all
  has_many :bi_interventions, dependent: :delete_all

  validates :title, presence: true, length: { maximum: 160 }
  validates :kind, inclusion: { in: KINDS }
  validates :state, inclusion: { in: STATES }
  validates :size, inclusion: { in: SIZES }
  validate :metric_known

  before_validation :clean_json, :from_metric, :set_state

  scope :with_control, -> { where.not(control: nil) }

  def metric_key = spec.to_h['metric']

  def metric = Bi::Catalog.find(metric_key)

  def informative? = control.blank?

  def learning? = state == 'learning' && learning_until.present? && learning_until >= Time.current.to_date

  # Para la campanita (Notification control_board_alert).
  def push_event_data = { id: id, title: title, dashboard_id: bi_dashboard_id }

  private

  def clean_json
    self.account_id ||= bi_dashboard&.account_id
    self.spec = spec.to_h.stringify_keys
    self.control = control.presence&.to_h&.stringify_keys
  end

  # El área y la clase salen de la métrica.
  def from_metric
    return unless metric

    self.area = metric.area_group if new_record?
    self.kind = metric.list? ? 'list' : 'metric'
  end

  # Sin control es informativo; al ponerle control empieza «aprendiendo» (2 semanas sin avisos ni rojos).
  def set_state
    self.state = 'informative' if control.blank?
    self.state = 'learning' if control.present? && state == 'informative'
    self.learning_until ||= Time.current.to_date + LEARNING_DAYS if state == 'learning'
  end

  def metric_known
    errors.add(:spec, 'tiene una métrica que no existe') unless metric
  end
end

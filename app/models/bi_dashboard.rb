# frozen_string_literal: true

# Tablero de control (Plan-Informes-BI, BI1): un tablero guardado. Guarda sus indicadores (BiIndicator), no los
# números ni las gráficas: el dashboard se genera cada vez (Bi::Board::Layout) con los permisos de quien lo abre
# (el vendedor ve lo suyo, quien ve «todo» ve todo). Se arma en el Constructor › Tableros (Administrador) y se abre en
# Informes › Tableros de control, en el celular o con Dali.
#
#   shared: all (todos los que entran a Informes) · roles (los roles de access_role_ids) · private (solo su dueño)
#   filters: { 'period' => 'this_month', 'seller_id' => nil } el filtro general por omisión
#   stats: lo que se mide del piloto (aperturas por semana)
#   sections: [{ 'key' =>, 'name' => }] las secciones propias en su orden (Constructor); vacío = se agrupa por área
class BiDashboard < ApplicationRecord
  AREAS = %w[sales collections attention operation clients money ai free].freeze
  SHARES = %w[all roles private].freeze
  MAX_SECTIONS = 20

  belongs_to :account
  belongs_to :user, optional: true
  has_many :bi_indicators, -> { order(pinned: :desc, position: :asc, id: :asc) }, dependent: :destroy, inverse_of: :bi_dashboard

  validates :name, presence: true, length: { maximum: 120 }
  validates :area, inclusion: { in: AREAS }
  validates :shared, inclusion: { in: SHARES }

  before_validation { self.access_role_ids = Array(access_role_ids).map(&:to_i).uniq }
  before_validation :clean_sections

  # ¿Lo puede abrir? El Administrador todos; los demás, los compartidos con todos, con su rol, o los suyos.
  def visible_to?(account_user)
    return false unless account_user
    return true if account_user.administrator? || user_id == account_user.user_id
    return shared == 'all' unless shared == 'roles'

    access_role_ids.include?(account_user.access_role&.id || AccessRole.default_for(account).id)
  end

  def self.visible_for(account_user)
    where(account_id: account_user.account_id).order(:position, :id).select { |board| board.visible_to?(account_user) }
  end

  def custom_sections? = sections.present?

  # Piloto (BI1a): cuántas veces se abrió por semana (últimas 12).
  def count_open!
    week = Time.current.to_date.beginning_of_week.iso8601
    opens = stats.to_h.fetch('opens', {}).merge(week => stats.to_h.dig('opens', week).to_i + 1)
    update_columns(stats: stats.to_h.merge('opens' => opens.sort.last(12).to_h, 'last_open_at' => Time.current.iso8601)) # rubocop:disable Rails/SkipsModelValidations
  end

  private

  def clean_sections
    seen = {}
    self.sections = Array(sections).filter_map do |section|
      section = section.to_h.stringify_keys
      key = section['key'].to_s.strip.first(40)
      next if key.blank? || seen[key]

      seen[key] = true
      { 'key' => key, 'name' => section['name'].to_s.strip.first(60) }
    end.first(MAX_SECTIONS)
  end
end

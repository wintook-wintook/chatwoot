# frozen_string_literal: true

# == Schema Information
#
# Table name: tracking_campaigns
#
#  id                       :bigint           not null, primary key
#  audience                 :jsonb            not null
#  brief                    :jsonb            not null
#  daily_cap                :integer
#  email_subject            :string
#  email_subject_b          :string
#  ends_at                  :datetime
#  engine                   :string           default("1"), not null
#  entry_delay_minutes      :integer          default(0), not null
#  event_status             :string
#  handoff_due_hours        :integer
#  handoff_escalate_hours   :integer
#  mode                     :string           default("batch"), not null
#  name                     :string           not null
#  objective                :string
#  paused_at                :datetime
#  paused_reason            :string
#  purpose                  :string           default("follow_up"), not null
#  respect_working_hours    :boolean          default(TRUE), not null
#  retry_not_now            :boolean          default(TRUE), not null
#  scheduled_for            :datetime
#  scoring                  :jsonb            not null
#  status                   :string           default("running"), not null
#  stop_when_not_interested :boolean          default(TRUE), not null
#  stop_when_wrong_person   :boolean          default(TRUE), not null
#  subject_ab_winner        :string
#  touches                  :jsonb            not null
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  account_id               :bigint           not null
#  event_id                 :bigint
#  handoff_board_id         :bigint
#  handoff_column_id        :bigint
#  inbox_id                 :bigint
#  tracking_template_id     :bigint
#  user_id                  :bigint
#
# Indexes
#
#  index_tracking_campaigns_on_account_id              (account_id)
#  index_tracking_campaigns_on_account_id_and_purpose  (account_id,purpose)
#  index_tracking_campaigns_on_account_id_and_status   (account_id,status)
#  index_tracking_campaigns_on_event_id                (event_id)
#  index_tracking_campaigns_on_inbox_id                (inbox_id)
#  index_tracking_campaigns_on_tracking_template_id    (tracking_template_id)
#  index_tracking_campaigns_on_user_id                 (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (event_id => events.id) ON DELETE => nullify
#  fk_rails_...  (inbox_id => inboxes.id)
#  fk_rails_...  (tracking_template_id => tracking_templates.id)
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#

# ================================================================================
# Modelo: TrackingCampaign
# ================================================================================
# Agrupador con nombre de una asignación masiva de seguimientos (Agente IA).
# Reúne los ContactTracking creados en una misma corrida del bulk assign para
# poder medir, en el dashboard, qué pasó con la campaña (enviados, respondieron,
# agendaron, finalizados). NO es el Campaign nativo de Chatwoot (envíos).
#
# proyecto@automatizacion_campanas — LA VENTANA (docs/automatizacion_campanas_plan.md §3):
#   batch       Por lote: audiencia fija (segmento o etiqueta), tomada al crear.
#   continuous  Continua: audiencia dinámica, la inscriben las automatizaciones.
# `scheduled_for` es el INICIO de la ventana y `ends_at` su fin (opcional). Cada contacto
# que entra, o que se intentó meter, es una TrackingCampaignEntry.
#
# Motor (engine): '1' la de siempre (CampaignForm, Agentes a medida); '2' «Campaña con Vendedor IA»
# (Motor2CampaignWizard): la campaña trae su oferta (brief) y sus toques por canal (touches) y la atiende un
# «Vendedor de campaña» (TrackingCampaigns::Motor2Brief).
#
# Guardada (saved): la campaña existe pero no corre — no inscribe a nadie (ni por lote ni
# por automatización) hasta que alguien la pone en curso (TrackingCampaigns::Launch).
# ================================================================================

class TrackingCampaign < ApplicationRecord
  STATUSES = %w[saved draft running paused finished].freeze
  MODES = %w[batch continuous].freeze
  # prospeccion V0: seguimiento (ya te conocen) o prospección (clientes nuevos).
  PURPOSES = %w[follow_up prospecting].freeze
  ENGINES = %w[1 2].freeze

  # §10.12 (D20, D25): qué hace la campaña con lo que la IA leyó en la respuesta del cliente.
  REPLY_OPTIONS = %i[stop_when_not_interested stop_when_wrong_person retry_not_now].freeze

  belongs_to :account
  belongs_to :tracking_template, optional: true
  belongs_to :inbox, optional: true
  belongs_to :user, optional: true
  # prospeccion P2: a qué tablero/columna de Oportunidades entra el interesado
  belongs_to :handoff_board, class_name: 'KanbanTypeProcess', optional: true
  belongs_to :handoff_column, class_name: 'KanbanProcess', optional: true

  belongs_to :event, optional: true # Plan-Eventos E3 — la campaña de un evento
  has_many :contact_trackings, dependent: :nullify
  has_many :entries, class_name: 'TrackingCampaignEntry', dependent: :delete_all
  has_many :clicks, class_name: 'TrackingCampaignClick', dependent: :delete_all # Campaña con Vendedor IA
  # Campaña con Vendedor IA — «Imágenes y archivos de esta oferta» (con su regla en rules).
  has_many :files, class_name: 'AiAgentAttachment', dependent: :destroy
  # Campaña con Vendedor IA — «Prueba real»: la copia que va solo a los contactos de prueba (TrackingCampaigns::Motor2TestRun).
  belongs_to :test_of, class_name: 'TrackingCampaign', optional: true
  has_many :test_runs, class_name: 'TrackingCampaign', foreign_key: :test_of_id, dependent: :destroy, inverse_of: :test_of

  validates :name, presence: true, length: { minimum: 2, maximum: 120 }
  validates :status, inclusion: { in: STATUSES }
  validates :event_status, inclusion: { in: ->(_) { EventAttendee.statuses.keys } }, allow_nil: true
  # El objective se copia de la plantilla (que permite hasta 500). Sin esta
  # validación explícita, la de ApplicationRecord lo limitaría a 255 y el
  # create! reventaría con RecordInvalid en plantillas de objective largo.
  validates :objective, length: { maximum: 500 }, allow_nil: true
  # prospeccion F1: asunto del primer correo cuando la bandeja es de correo.
  validates :email_subject, length: { maximum: TrackingCampaigns::EmailSubject::MAX_LENGTH }, allow_nil: true
  # prospeccion P3: prueba A/B de asuntos (el A es email_subject)
  validates :email_subject_b, length: { maximum: TrackingCampaigns::EmailSubject::MAX_LENGTH }, allow_nil: true
  validates :subject_ab_winner, inclusion: { in: TrackingCampaigns::SubjectTest::VARIANTS }, allow_nil: true
  validates :mode, inclusion: { in: MODES }
  validates :engine, inclusion: { in: ENGINES }
  validates :purpose, inclusion: { in: PURPOSES }
  validates :entry_delay_minutes, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :daily_cap, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  # prospeccion P2: horas hábiles (vacío = sin plazo / no escalar)
  validates :handoff_due_hours, :handoff_escalate_hours, numericality: { only_integer: true, in: 1..720 }, allow_nil: true
  validate :handoff_column_in_board
  validate :window_order

  scope :active, -> { where(status: %w[saved draft running paused]) }
  # Las de verdad: sin las copias de «Prueba real».
  scope :real, -> { where(test_of_id: nil) }

  # Estado al ponerla en curso: inicio futuro → Programada (la abre WindowJob); si no, En curso.
  def self.status_for(starts, now = Time.current)
    starts > now ? 'draft' : 'running'
  end

  # fix/campanas (punto 2): pausada A MANO = el Agente IA tampoco contesta a quien ya respondió.
  # La pausa por un error de Meta (paused_reason) solo frena los envíos: la plática sigue.
  LIVE_TRACKING_STATUSES = %w[active scheduled pending paused].freeze

  # Pausada a mano, o terminada con «Terminar y que la IA deje de contestar» (brief.ai_off).
  def silenced?
    (status == 'paused' && paused_reason.blank?) || ai_off?
  end

  def ai_off?
    status == 'finished' && ActiveModel::Type::Boolean.new.cast(brief.to_h['ai_off']) == true
  end

  # ¿La conversación tiene un seguimiento de una campaña que calla a la IA (TrackingCampaigns::Silence)? Lo pregunta
  # Message#analyze_for_active_trackings antes de pasarle el mensaje a cualquier IA (y Motor2::ReplyJob otra vez).
  def self.silences_conversation?(conversation_id) = TrackingCampaigns::Silence.conversation?(conversation_id)

  def continuous?
    mode == 'continuous'
  end

  # Campaña con Vendedor IA (Motor 2.0): su oferta y sus toques viven aquí, no en el agente.
  def motor2?
    engine == '2'
  end

  # Campaña con Vendedor IA: cuántos toques pueden salir ese día (nil = sin tope). Calentando el dominio, el tope
  # arranca en Motor2Brief::WARMUP_START y se duplica cada día desde que empezó.
  # Sus archivos con la regla de cada uno: { nombre => rules } (como TrackingTemplate#file_rules).
  def file_rules = offer_files.to_h { |f| [f.name, f.rules.to_h] }

  # Los archivos de la oferta (la copia de «Prueba real» usa los de su campaña).
  def offer_files = AiAgentAttachment.of_campaign(self).order(:id)

  def daily_send_cap(day)
    return nil if daily_cap.blank?
    return daily_cap unless motor2? && brief.to_h['warmup'] == true

    started = (scheduled_for || created_at).in_time_zone(day.time_zone).to_date
    TrackingCampaigns::Motor2Brief.warmup_cap(daily_cap, (day.to_date - started).to_i)
  end

  # La copia de «Prueba real»: sus toques salen cada pocos minutos y no aparece en listados.
  def test_run?
    test_of_id.present?
  end

  def prospecting?
    purpose == 'prospecting'
  end

  # prospeccion P2: con tablero de entrega, el interesado se entrega solo (§10.12: en todas).
  def auto_handoff?
    handoff_board_id.present? && handoff_column_id.present?
  end

  # prospeccion P2: lo que muestran el detalle y el modal «Entrega de interesados».
  def handoff_settings
    { handoff_board_id: handoff_board_id, handoff_column_id: handoff_column_id,
      handoff_due_hours: handoff_due_hours, handoff_escalate_hours: handoff_escalate_hours,
      handoff_board_name: handoff_board&.process_name, handoff_column_name: handoff_column&.type_process_name }
  end

  def saved?
    status == 'saved'
  end

  # ¿La ventana acepta inscripciones en este momento? Pausada y terminada, nunca; antes del
  # inicio sí: la inscripción queda programada para el inicio (plan §3.2).
  def accepting_entries?(at = Time.current)
    %w[draft running].include?(status) && (ends_at.nil? || at <= ends_at)
  end

  # Estadísticas agregadas de los seguimientos de la campaña (alimentan el dashboard).
  def stats
    grouped = contact_trackings.group(:status).count
    {
      total: grouped.values.sum,
      pending: grouped.fetch('pending', 0) + grouped.fetch('scheduled', 0),
      active: grouped.fetch('active', 0) + grouped.fetch('paused', 0),
      completed: grouped.fetch('completed', 0),
      failed: grouped.fetch('failed', 0) + grouped.fetch('cancelled', 0)
    }
  end

  private

  def window_order
    return if ends_at.blank? || scheduled_for.blank? || ends_at > scheduled_for

    errors.add(:ends_at, 'debe ser posterior al inicio')
  end

  # prospeccion P2: la columna es del tablero elegido y los dos son de esta cuenta.
  def handoff_column_in_board
    return if handoff_board_id.blank? && handoff_column_id.blank?
    return errors.add(:handoff_column_id, 'elige el tablero y la columna') if handoff_board.nil? || handoff_column.nil?
    return errors.add(:handoff_board_id, 'no es de esta cuenta') if handoff_board.account_id != account_id

    errors.add(:handoff_column_id, 'no es de ese tablero') if handoff_column.kanban_type_process_id != handoff_board_id
  end
end

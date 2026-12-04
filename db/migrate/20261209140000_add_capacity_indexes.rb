# frozen_string_literal: true

# Estudio de capacidad, parte 1 (2026-12-04, antes de subir a productivo): los índices que van a pesar cuando crezca la
# base. Se crean CONCURRENTLY (sin bloquear las tablas en producción) y solo si no existen.
class AddCapacityIndexes < ActiveRecord::Migration[7.0]
  disable_ddl_transaction!

  # [tabla, columnas, opciones]
  INDEXES = [
    # Agentes listos / métricas de motor 2: seguimientos por plantilla (sin cuenta).
    [:contact_trackings, %i[tracking_template_id created_at], {}],
    # Casos por responsable (Access::Grant, Mi resumen, Cómo voy, reportes): no había ninguno.
    [:case_tickets, %i[assignee_id status], {}],
    # Lista de casos ordenada por creación y reportes por rango.
    [:case_tickets, %i[account_id created_at], {}],
    # CaseSlaMonitorJob cada 15 min: abiertos con SLA a tiempo o en riesgo (status 6/7/8 = resuelto/cerrado/cancelado).
    [:case_tickets, %i[sla_status], { where: 'status NOT IN (6, 7, 8) AND sla_status IN (0, 1)',
                                      name: 'index_case_tickets_sla_open' }],
    # CaseSlaMonitorJob: cierre automático de resueltos.
    [:case_tickets, %i[resolved_at], { where: 'status = 6', name: 'index_case_tickets_resolved_at_resolved' }],
    # Embudo de contactos: movimientos por tablero.
    [:kanban_moves, %i[kanban_type_process_id created_at], {}],
    # Tareas vencidas / hoy / semana.
    [:case_tasks, %i[account_id status due_at], {}],
    # Agenda y Mi día del organizador.
    [:case_meetings, %i[organizer_id starts_at], {}],
    # Recordatorio a participantes cada 5 min y visitas vencidas (status 0/4 = agendada/reagendada).
    [:case_meetings, %i[starts_at], { where: 'status IN (0, 4)', name: 'index_case_meetings_active_starts_at' }],
    # Cada toque de campaña por correo pregunta si ya hizo clic.
    [:tracking_campaign_clicks, %i[contact_tracking_id], {}],
    # Dinero en juego: eventos de la cuenta por tipo.
    [:case_events, %i[account_id event_type], {}],
    # Limpieza de avisos viejos (cada 5 min).
    [:notifications, %i[created_at], {}],
    # Tope diario de plantillas por número en el despachador.
    [:tracking_deliveries, %i[created_at], {}]
  ].freeze

  def up
    INDEXES.each do |table, columns, options|
      add_index table, columns, **options, algorithm: :concurrently, if_not_exists: true
    end
  end

  def down
    INDEXES.each do |table, columns, options|
      remove_index table, column: columns, name: options[:name], algorithm: :concurrently, if_exists: true
    end
  end
end

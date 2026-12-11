/* global axios */
// @tickets_cases — Tareas/subtareas de un ticket
import ApiClient from './ApiClient';
import { browserZone } from './fieldVisits';

class CaseTasksAPI extends ApiClient {
  constructor() {
    super('case_tickets', { accountScoped: true });
  }

  getAll(ticketId) {
    return axios.get(`${this.url}/${ticketId}/tasks`);
  }

  // @tickets_cases — Bandeja de tareas (F1): índice a nivel cuenta, no anidado.
  // filters: { assignee_id, status, due, case_type_id, q, page, item_type }
  // item_type: '' (fusiona tareas + reuniones agendadas) | 'task' | 'meeting'
  getMine(filters = {}) {
    const base = this.url.replace(/case_tickets$/, 'case_tasks');
    return axios.get(base, { params: { tz: browserZone(), ...filters } });
  }

  // Plan-Bandeja-Prioridad F2 — orden propio de «Mi día» (reemplaza el plan del
  // día): day = fecha LOCAL 'YYYY-MM-DD', taskIds = ids en el orden elegido.
  saveMyDayPlan(day, taskIds) {
    const base = this.url.replace(/case_tickets$/, 'case_tasks');
    return axios.put(`${base}/my_day_plan`, { day, task_ids: taskIds });
  }

  // Tareas con el cliente — «Esperando al cliente» en Mi día (las de los casos donde userId es responsable).
  clientWatch(userId) {
    const base = this.url.replace(/case_tickets$/, 'case_tasks');
    return axios.get(`${base}/client_watch`, {
      params: userId ? { user_id: userId } : {},
    });
  }

  // «Pendientes» del contacto o de la organización: { contact_id } | { organization_id } → cuántas vencidas,
  // de hoy, próximas, sin fecha, agendadas, del cliente, que se repiten y lo que sigue.
  clientPending(params) {
    const base = this.url.replace(/case_tickets$/, 'case_tasks');
    return axios.get(`${base}/client_pending`, {
      params: { tz: browserZone(), ...params },
    });
  }

  // «Recordarle»: le escribe al cliente por su conversación con el enlace de su portal.
  remindClient(taskId) {
    const base = this.url.replace(/case_tickets$/, 'case_tasks');
    return axios.post(`${base}/${taskId}/remind_client`);
  }

  // Plan-Bandeja-Prioridad F4 — «Plan de mi día» con IA (explica, no reordena).
  myDayAi(day, tz) {
    const base = this.url.replace(/case_tickets$/, 'case_tasks');
    return axios.post(`${base}/my_day_ai`, { day, tz });
  }

  // `notifyClient`: tarea del cliente — avisarle con el enlace de su portal.
  createTask(ticketId, data, { notifyClient = false } = {}) {
    return axios.post(`${this.url}/${ticketId}/tasks`, {
      case_task: data,
      notify_client: notifyClient,
    });
  }

  // `flags` viaja FUERA de `case_task`: son acciones del momento (cancelar las
  // reuniones huérfanas, extender la serie), no atributos de la tarea.
  updateTask(ticketId, id, data, flags = {}) {
    return axios.patch(`${this.url}/${ticketId}/tasks/${id}`, {
      case_task: data,
      ...flags,
    });
  }

  deleteTask(ticketId, id) {
    return axios.delete(`${this.url}/${ticketId}/tasks/${id}`);
  }

  // Cancelar con motivo: { reason_id, comment, minutes }.
  // Pasarla a la agenda (o una sesión ligada con keep_task): { starts_at, ends_at, … }.
  schedule(ticketId, id, data) {
    return axios.post(`${this.url}/${ticketId}/tasks/${id}/schedule`, data);
  }

  cancelTask(ticketId, id, reason) {
    return axios.post(`${this.url}/${ticketId}/tasks/${id}/cancel`, reason);
  }

  // Tareas con el cliente — lo que pasó en su portal; responderle o regresarla.
  clientEntries(ticketId, id) {
    return axios.get(`${this.url}/${ticketId}/tasks/${id}/client_entries`);
  }

  replyClient(ticketId, id, content) {
    return axios.post(`${this.url}/${ticketId}/tasks/${id}/client_entries`, {
      content,
    });
  }

  returnToClient(ticketId, id, reason) {
    return axios.post(
      `${this.url}/${ticketId}/tasks/${id}/client_entries/return`,
      { reason }
    );
  }
}

export default new CaseTasksAPI();

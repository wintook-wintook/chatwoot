/* global axios */
// Plan-Agenda — tareas de captura rápida, sin caso. Las `create/update/delete` de ApiClient.
import ApiClient from './ApiClient';

class QuickTasksAPI extends ApiClient {
  constructor() {
    super('quick_tasks', { accountScoped: true });
  }

  // Pasarla a la agenda: { starts_at, ends_at, location, … }.
  schedule(id, data) {
    return axios.post(`${this.url}/${id}/schedule`, data);
  }

  // Ligarla a un caso abierto: desde ahí vive en el caso.
  linkCase(id, caseTicketId) {
    return axios.post(`${this.url}/${id}/link_case`, {
      case_ticket_id: caseTicketId,
    });
  }

  // Cancelar con motivo: { reason_id, comment, minutes }.
  cancel(id, reason) {
    return axios.post(`${this.url}/${id}/cancel`, reason);
  }
}

export default new QuickTasksAPI();

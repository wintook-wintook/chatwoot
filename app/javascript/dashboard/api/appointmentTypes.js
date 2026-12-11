/* global axios */
// Plan-Agenda-Citas — tipos de cita, horarios libres, horarios por persona y recursos (módulo Agenda avanzada).
import ApiClient from './ApiClient';

class AppointmentTypesAPI extends ApiClient {
  constructor() {
    super('appointment_types', { accountScoped: true });
  }

  // { appointment_types, resources, schedules, pro, can_edit }
  list() {
    return axios.get(this.url);
  }

  create(appointmentType) {
    return axios.post(this.url, { appointment_type: appointmentType });
  }

  update(id, appointmentType) {
    return axios.patch(`${this.url}/${id}`, {
      appointment_type: appointmentType,
    });
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  // Crea los tipos desde la configuración de citas de cada agente.
  importFromAgents() {
    return axios.post(`${this.url}/import`);
  }

  slots(id, params) {
    return axios.get(`${this.url}/${id}/slots`, { params });
  }

  saveSchedules(schedules) {
    return axios.put(`${this.url}/schedules`, { schedules });
  }

  // deposit: 'paid' · confirmation: 'confirmed'
  mark(meetingId, change) {
    return axios.post(`${this.url}/mark`, { meeting_id: meetingId, ...change });
  }

  report(days = 30) {
    return axios.get(`${this.url}/report`, { params: { days } });
  }

  saveResources(resources) {
    return axios.put(`${this.url}/resources`, { resources });
  }
}

export default new AppointmentTypesAPI();

/* global axios */
// Plan-Servicio-Taller-Equipos — recibir un equipo, el panel «Taller» de la orden, lecturas y refacciones.
import ApiClient from './ApiClient';

class WorkshopAPI extends ApiClient {
  constructor() {
    super('', { accountScoped: true });
  }

  get base() {
    return this.baseUrl();
  }

  // FormData (con fotos) → { case_ticket_id, folio, warnings }
  receive(formData) {
    return axios.post(`${this.base}/workshop_receptions`, formData);
  }

  // Servicio › Equipos: { customer_assets, total, per_page }
  equipment(params) {
    return axios.get(`${this.base}/customer_assets/list`, { params });
  }

  lookup(identifier) {
    return axios.get(`${this.base}/customer_assets/lookup`, {
      params: { identifier },
    });
  }

  panel(orderId) {
    return axios.get(`${this.base}/case_tickets/${orderId}/workshop`);
  }

  reading(orderId, value) {
    return axios.post(`${this.base}/case_tickets/${orderId}/workshop/reading`, {
      value,
    });
  }

  addPart(orderId, part) {
    return axios.post(`${this.base}/case_tickets/${orderId}/part_orders`, {
      part_order: part,
    });
  }

  updatePart(orderId, id, part) {
    return axios.patch(
      `${this.base}/case_tickets/${orderId}/part_orders/${id}`,
      { part_order: part }
    );
  }

  removePart(orderId, id) {
    return axios.delete(
      `${this.base}/case_tickets/${orderId}/part_orders/${id}`
    );
  }
}

export default new WorkshopAPI();

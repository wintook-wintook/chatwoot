/* global axios */
// Plan-Organizador-Sectores F1.4 — pedidos al proveedor de una venta (oportunidad).
import ApiClient from './ApiClient';

class PurchaseOrdersAPI extends ApiClient {
  constructor() {
    super('case_tickets', { accountScoped: true });
  }

  panel(ticketId) {
    return axios.get(`${this.url}/${ticketId}/purchase_orders`);
  }

  add(ticketId, order) {
    return axios.post(`${this.url}/${ticketId}/purchase_orders`, {
      purchase_order: order,
    });
  }

  change(ticketId, id, order) {
    return axios.patch(`${this.url}/${ticketId}/purchase_orders/${id}`, {
      purchase_order: order,
    });
  }

  remove(ticketId, id) {
    return axios.delete(`${this.url}/${ticketId}/purchase_orders/${id}`);
  }
}

export default new PurchaseOrdersAPI();

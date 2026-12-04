/* global axios */
// Ventas › Horas por cobrar (Plan-Organizador-Sectores F1.3).
import ApiClient from './ApiClient';

class BillableHoursAPI extends ApiClient {
  constructor() {
    super('billable_hours', { accountScoped: true });
  }

  list(month) {
    return axios.get(this.url, { params: { month } });
  }

  // client = { organization_id } o { contact_id }
  quote(month, client) {
    return axios.post(`${this.url}/quote`, { month, ...client });
  }

  settings(billableItemId) {
    return axios.patch(`${this.url}/settings`, {
      billable_item_id: billableItemId || null,
    });
  }
}

export default new BillableHoursAPI();

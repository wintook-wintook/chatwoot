/* global axios */
// Plan-Organizador-Sectores F2 — pagos del cliente (C-PAGO-CLI) y rentabilidad por cliente (C-RENTAB).
import ApiClient from './ApiClient';

const formData = data => {
  const form = new FormData();
  Object.entries(data).forEach(([key, value]) => {
    if (value !== undefined && value !== null && value !== '')
      form.append(key, value);
  });
  return form;
};

class ClientPaymentsAPI extends ApiClient {
  constructor() {
    super('client_payments', { accountScoped: true });
  }

  list(params) {
    return axios.get(this.url, { params });
  }

  // data: concept, amount, due_on, note, user_id, organization_id | contact_id, attachment (File)
  create(data) {
    return axios.post(this.url, formData(data));
  }

  change(id, data) {
    return axios.patch(`${this.url}/${id}`, formData(data));
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  confirm(id) {
    return axios.post(`${this.url}/${id}/confirm`);
  }

  giveBack(id, reason) {
    return axios.post(`${this.url}/${id}/return`, { reason });
  }

  profitability(params) {
    return axios.get(this.url.replace('client_payments', 'profitability'), {
      params,
    });
  }

  saveHourlyCost(hourlyCost) {
    return axios.patch(
      `${this.url.replace('client_payments', 'profitability')}/settings`,
      { hourly_cost: hourlyCost }
    );
  }
}

export default new ClientPaymentsAPI();

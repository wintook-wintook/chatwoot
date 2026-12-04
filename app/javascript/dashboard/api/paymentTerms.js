/* global axios */
// Catálogos › Condiciones de pago («Contado», «Crédito 30 días»…): las que se eligen en la cotización y en el cliente.
import ApiClient from './ApiClient';

class PaymentTermsAPI extends ApiClient {
  constructor() {
    super('payment_terms', { accountScoped: true });
  }

  // { payment_terms, presets, can_edit }
  list() {
    return axios.get(this.url);
  }

  add(data) {
    return axios.post(this.url, { payment_term: data });
  }

  change(id, data) {
    return axios.patch(`${this.url}/${id}`, { payment_term: data });
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  addPresets(names) {
    return axios.post(`${this.url}/presets`, { names });
  }
}

export default new PaymentTermsAPI();

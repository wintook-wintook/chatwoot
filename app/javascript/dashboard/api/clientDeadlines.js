/* global axios */
// Vencimientos del cliente (va con Obligaciones): e.firma, CSD y lo que se le vence.
import ApiClient from './ApiClient';

const formData = data => {
  const form = new FormData();
  Object.entries(data).forEach(([key, value]) => {
    if (value !== undefined && value !== null && value !== '')
      form.append(key, value);
  });
  return form;
};

class ClientDeadlinesAPI extends ApiClient {
  constructor() {
    super('client_deadlines', { accountScoped: true });
  }

  list(params) {
    return axios.get(this.url, { params });
  }

  // data: organization_id, kind, label, expires_on, user_id, certificate (File .cer)
  create(data) {
    return axios.post(this.url, formData(data));
  }

  change(id, data) {
    return axios.patch(`${this.url}/${id}`, formData(data));
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }
}

export default new ClientDeadlinesAPI();

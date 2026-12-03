/* global axios */
// Catálogos › Condiciones generales: bloques de texto de condiciones (con variables) que se eligen en la cotización.
import ApiClient from './ApiClient';

class GeneralConditionsAPI extends ApiClient {
  constructor() {
    super('general_conditions', { accountScoped: true });
  }

  // { general_conditions, variables, can_edit }
  list() {
    return axios.get(this.url);
  }

  add(data) {
    return axios.post(this.url, { general_condition: data });
  }

  change(id, data) {
    return axios.patch(`${this.url}/${id}`, { general_condition: data });
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }
}

export default new GeneralConditionsAPI();

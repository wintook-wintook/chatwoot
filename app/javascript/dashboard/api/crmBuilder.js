/* global axios */
// Plan-Constructor-CRM — «Construye tu Kontrolya con Dali».
import ApiClient from './ApiClient';

class CrmBuilderAPI extends ApiClient {
  constructor() {
    super('crm_builder', { accountScoped: true });
  }

  // { plan, messages, snapshot, changes, kept, last_built, modules, assistant_name, available }
  show() {
    return axios.get(this.url);
  }

  send(content) {
    return axios.post(`${this.url}/messages`, { content });
  }

  savePlan(plan) {
    return axios.patch(`${this.url}/plan`, { plan });
  }

  // → estado + built: { done, skipped }
  build() {
    return axios.post(`${this.url}/build`);
  }

  // → estado + undone: { undone, kept }
  undo() {
    return axios.post(`${this.url}/undo`);
  }

  reset() {
    return axios.post(`${this.url}/reset`);
  }
}

export default new CrmBuilderAPI();

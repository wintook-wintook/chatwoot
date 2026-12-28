/* global axios */
// Dali Soporte por canales (docs/dali_soporte_canales_plan.md C4) — pestaña «Dali Soporte» de una bandeja.
import ApiClient from './ApiClient';

class DaliSupportAPI extends ApiClient {
  constructor() {
    super('inboxes', { accountScoped: true });
  }

  // { available: false } si en esta bandeja no aplica.
  show(inboxId) {
    return axios.get(`${this.url}/${inboxId}/dali_support`);
  }

  update(inboxId, active) {
    return axios.patch(`${this.url}/${inboxId}/dali_support`, { active });
  }

  unlink(inboxId, linkId) {
    return axios.delete(`${this.url}/${inboxId}/dali_support/links/${linkId}`);
  }
}

export default new DaliSupportAPI();

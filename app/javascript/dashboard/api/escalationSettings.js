/* global axios */
// Escalamiento por bandeja (2026-12-08): la pestaña «Escalamiento» de una bandeja.
import ApiClient from './ApiClient';

class EscalationSettingsAPI extends ApiClient {
  constructor() {
    super('inboxes', { accountScoped: true });
  }

  show(inboxId) {
    return axios.get(`${this.url}/${inboxId}/escalation_settings`);
  }

  update(inboxId, settings) {
    return axios.patch(`${this.url}/${inboxId}/escalation_settings`, settings);
  }
}

export default new EscalationSettingsAPI();

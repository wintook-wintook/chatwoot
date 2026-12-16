/* global axios */
// Reglas de envío de campañas de una bandeja (2026-12-15, TrackingCampaigns::SendRules).
import ApiClient from './ApiClient';

class CampaignRulesAPI extends ApiClient {
  constructor() {
    super('inboxes', { accountScoped: true });
  }

  show(inboxId) {
    return axios.get(`${this.url}/${inboxId}/campaign_rules`);
  }

  update(inboxId, rules) {
    return axios.patch(`${this.url}/${inboxId}/campaign_rules`, rules);
  }
}

export default new CampaignRulesAPI();

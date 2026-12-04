/* global axios */
// Reglas de uso (N-REGLAS) — Mi resumen › Reglas de uso: cumplimiento por persona y «Corregir».
import ApiClient from './ApiClient';

class UsageRulesAuditAPI extends ApiClient {
  constructor() {
    super('usage_rules_audit', { accountScoped: true });
  }

  show(params = {}) {
    return axios.get(this.url, { params });
  }

  items(params) {
    return axios.get(`${this.url}/items`, { params });
  }
}

export default new UsageRulesAuditAPI();

/* global axios */
import ApiClient from './ApiClient';

// Informes › Por usuario (2026-12-07): cómo atiende cada persona y lo que contestó la IA (Reports::AttentionByUser).
class AttentionReportAPI extends ApiClient {
  constructor() {
    super('attention_report', { accountScoped: true });
  }

  fetch({ since, until, businessHours } = {}) {
    return axios.get(this.url, {
      params: { since, until, business_hours: businessHours || undefined },
    });
  }
}

export default new AttentionReportAPI();

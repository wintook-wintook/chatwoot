/* global axios */
// Plan-Organizador-Sectores F1.6 — cobro por hitos de una cotización.
import ApiClient from './ApiClient';

class QuoteMilestonesAPI extends ApiClient {
  constructor() {
    super('quotes', { accountScoped: true });
  }

  list(quoteId) {
    return axios.get(`${this.url}/${quoteId}/milestones`);
  }

  // rows: [{ id?, label, percent | amount, due_kind, due_on }] o template: 'half' | 'three'
  save(quoteId, { milestones, template }) {
    return axios.put(
      `${this.url}/${quoteId}/milestones`,
      template ? { template } : { milestones }
    );
  }

  due(quoteId, id) {
    return axios.post(`${this.url}/${quoteId}/milestones/${id}/due`);
  }

  pay(quoteId, id) {
    return axios.post(`${this.url}/${quoteId}/milestones/${id}/pay`);
  }
}

export default new QuoteMilestonesAPI();

/* global axios */
// Fallas conocidas (K5): el recuadro «Falla nuestra» de un caso, solo en la cuenta de Kontrolya.
import ApiClient from './ApiClient';

class CaseFaultsAPI extends ApiClient {
  constructor() {
    super('case_tickets', { accountScoped: true });
  }

  get(ticketId) {
    return axios.get(`${this.url}/${ticketId}/fault`);
  }

  confirm(ticketId, workaround) {
    return axios.patch(`${this.url}/${ticketId}/fault`, { workaround });
  }

  sendNotice(ticketId, { text, published }) {
    return axios.post(`${this.url}/${ticketId}/fault/notice`, {
      text,
      published,
    });
  }
}

export default new CaseFaultsAPI();

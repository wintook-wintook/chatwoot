/* global axios */
import ApiClient from './ApiClient';

// Informes › Análisis de conversaciones: del equipo, de una persona o comparar al equipo (con enfoque).
class ConversationReviewsAPI extends ApiClient {
  constructor() {
    super('conversation_reviews', { accountScoped: true });
  }

  // «options» ya es una propiedad de ApiClient: por eso getOptions.
  getOptions(params = {}) {
    return axios.get(`${this.url}/options`, { params });
  }

  // «Sin atender ahora»: { user_id } opcional.
  unattended(params = {}) {
    return axios.get(`${this.url}/unattended`, { params });
  }

  run(payload) {
    return axios.post(this.url, payload);
  }
}

export default new ConversationReviewsAPI();

/* global axios */
// Los casos a los que está ligada una conversación (Conversations::CaseLinksController): el panel de la conversación
// los enseña con «Mover a otro caso» y «Desligar del caso» (esos van por CaseTicketsAPI).
import ApiClient from './ApiClient';

class ConversationCaseLinksAPI extends ApiClient {
  constructor() {
    super('conversations', { accountScoped: true });
  }

  get(conversationId) {
    return axios.get(`${this.url}/${conversationId}/case_links`);
  }
}

export default new ConversationCaseLinksAPI();

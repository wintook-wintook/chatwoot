/* global axios */
// Liga de prueba de un agente (2026-12-18): «Compartir prueba» en el probador del agente.
import ApiClient from './ApiClient';

class AgentDemoLinksAPI extends ApiClient {
  constructor() {
    super('agent_demo_links', { accountScoped: true });
  }

  list(agentId) {
    return axios.get(this.url, { params: { agent_id: agentId } });
  }
}

export default new AgentDemoLinksAPI();

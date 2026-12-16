/* global axios */
// IA de cortesía (2026-12-16, Kontrolya::AiTrial): una vez por cuenta, la activa el Administrador.
import ApiClient from './ApiClient';

class AiCourtesyAPI extends ApiClient {
  constructor() {
    super('ai_courtesy', { accountScoped: true });
  }

  show() {
    return axios.get(this.url);
  }

  activate() {
    return axios.post(this.url);
  }
}

export default new AiCourtesyAPI();

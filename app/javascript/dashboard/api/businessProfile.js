/* global axios */
// Ajustes › Tu empresa (Plan-Organizador-Sectores): sector y capacidades de la cuenta.
import ApiClient from './ApiClient';

class BusinessProfileAPI extends ApiClient {
  constructor() {
    super('business_profile', { accountScoped: true });
  }

  show() {
    return axios.get(this.url);
  }

  // { sector?, capabilities?: { key: true | false | null }, sector_request? }
  save(data) {
    return axios.patch(this.url, data);
  }

  // Módulos: el administrador activa la prueba de un módulo (una vez).
  startTrial(moduleKey) {
    return axios.post(`${this.url}/start_trial`, { module: moduleKey });
  }

  // Prender o apagar un módulo con licencia.
  toggleModule(moduleKey, enabled) {
    return axios.post(`${this.url}/toggle_module`, {
      module: moduleKey,
      enabled,
    });
  }

  // Activar un módulo con el código que da Kontrolya.
  redeemCode(code) {
    return axios.post(`${this.url}/redeem_code`, { code });
  }
}

export default new BusinessProfileAPI();

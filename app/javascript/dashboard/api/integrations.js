/* global axios */

import ApiClient from './ApiClient';

class IntegrationsAPI extends ApiClient {
  constructor() {
    super('integrations/apps', { accountScoped: true });
  }

  connectSlack(code) {
    return axios.post(`${this.baseUrl()}/integrations/slack`, { code });
  }

  updateSlack({ referenceId }) {
    return axios.patch(`${this.baseUrl()}/integrations/slack`, {
      reference_id: referenceId,
    });
  }

  listAllSlackChannels() {
    return axios.get(`${this.baseUrl()}/integrations/slack/list_all_channels`);
  }

  delete(integrationId) {
    return axios.delete(`${this.baseUrl()}/integrations/${integrationId}`);
  }

  createHook(hookData) {
    return axios.post(`${this.baseUrl()}/integrations/hooks`, hookData);
  }

  // Editar una integración ya conectada (2026-12-18): solo sus datos (settings).
  updateHook(hookId, settings) {
    return axios.patch(`${this.baseUrl()}/integrations/hooks/${hookId}`, {
      hook: { settings },
    });
  }

  deleteHook(hookId) {
    return axios.delete(`${this.baseUrl()}/integrations/hooks/${hookId}`);
  }

  // CrmZeus E1 — la prueba de conexión la hace el servidor (CRMZeus va en http y Wintook en https).
  testCrmzeusConnection({ apiUrlBase, apiAccessToken }) {
    return axios.post(
      `${this.baseUrl()}/integrations/crmzeus/test_connection`,
      {
        api_url_base: apiUrlBase,
        api_access_token: apiAccessToken,
      }
    );
  }

  // CrmZeus S0.1 — «Sistema administrativo (ERP)»: la conexión con el ERP de la cuenta (una sola).
  erp() {
    return axios.get(`${this.baseUrl()}/integrations/erp`);
  }

  updateErp(connection) {
    return axios.put(`${this.baseUrl()}/integrations/erp`, { connection });
  }

  testErp() {
    return axios.post(`${this.baseUrl()}/integrations/erp/test`);
  }

  disconnectErp() {
    return axios.delete(`${this.baseUrl()}/integrations/erp`);
  }

  fetchCaptainURL() {
    return axios.get(`${this.baseUrl()}/integrations/captain/sso_url`);
  }
}

export default new IntegrationsAPI();

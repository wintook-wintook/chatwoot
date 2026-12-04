/* global axios */
// Plan-Organizador-Sectores F2 — calendario de obligaciones (C-OBLIG) y documentos del cliente (C-DOCS-MES).
import ApiClient from './ApiClient';

class ObligationsAPI extends ApiClient {
  constructor() {
    super('obligations', { accountScoped: true });
  }

  types() {
    return axios.get(`${this.url}/types`);
  }

  createType(data) {
    return axios.post(`${this.url}/types`, data);
  }

  updateType(id, data) {
    return axios.patch(`${this.url}/types/${id}`, data);
  }

  removeType(id) {
    return axios.delete(`${this.url}/types/${id}`);
  }

  addPresets(keys) {
    return axios.post(`${this.url}/presets`, { keys });
  }

  // { organization_id } | { contact_id }
  assignments(params = {}) {
    return axios.get(`${this.url}/assignments`, { params });
  }

  // { obligation_type_ids, organization_ids, contact_ids, user_id }
  assign(data) {
    return axios.post(`${this.url}/assignments`, data);
  }

  updateAssignment(id, data) {
    return axios.patch(`${this.url}/assignments/${id}`, data);
  }

  removeAssignment(id) {
    return axios.delete(`${this.url}/assignments/${id}`);
  }

  board(params) {
    return axios.get(`${this.url}/board`, { params });
  }

  // status: pending | done | not_applicable
  mark(id, data) {
    return axios.patch(`${this.url}/${id}`, data);
  }

  documents(params = {}) {
    return axios.get(this.documentsUrl, { params });
  }

  createDocument(data) {
    return axios.post(this.documentsUrl, data);
  }

  updateDocument(id, data) {
    return axios.patch(`${this.documentsUrl}/${id}`, data);
  }

  removeDocument(id) {
    return axios.delete(`${this.documentsUrl}/${id}`);
  }

  documentStatus(period) {
    return axios.get(`${this.documentsUrl}/status`, { params: { period } });
  }

  askDocuments() {
    return axios.post(`${this.documentsUrl}/ask`);
  }

  get documentsUrl() {
    return `${this.baseUrl()}/document_requests`;
  }
}

export default new ObligationsAPI();

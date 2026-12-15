/* global axios */
// Google Drive de la empresa y almacenamiento de la cuenta (2026-12-11): Ajustes › Tu empresa y «Elegir de Drive».
import ApiClient from './ApiClient';

class DriveConnectionAPI extends ApiClient {
  constructor() {
    super('drive_connection', { accountScoped: true });
  }

  show() {
    return axios.get(this.url);
  }

  // → { url } de Google para autorizar
  connect() {
    return axios.post(this.url);
  }

  disconnect() {
    return axios.delete(this.url);
  }

  // → { token, api_key, app_id } para el selector de Google
  pickerToken() {
    return axios.get(`${this.url}/picker_token`);
  }

  storage() {
    return axios.get(this.url.replace('drive_connection', 'storage'));
  }

  // retention_months: null | 6 | 12 | 24
  updateStorage(data) {
    return axios.patch(this.url.replace('drive_connection', 'storage'), data);
  }
}

export default new DriveConnectionAPI();

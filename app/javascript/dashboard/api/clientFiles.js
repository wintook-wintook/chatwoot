/* global axios */
// Expediente del cliente (2026-12-10): la pestaña «Archivos» del caso, la organización y el contacto.
import ApiClient from './ApiClient';

const formData = data => {
  const form = new FormData();
  Object.entries(data).forEach(([key, value]) => {
    if (value !== undefined && value !== null && value !== '')
      form.append(key, value);
  });
  return form;
};

class ClientFilesAPI extends ApiClient {
  constructor() {
    super('client_files', { accountScoped: true });
  }

  // params: case_ticket_id | contact_id | organization_id, category_id, source, direction, q, page
  list(params) {
    return axios.get(this.url, { params });
  }

  // data: file, case_ticket_id | contact_id | organization_id, category_id, visible_to_client
  upload(data) {
    return axios.post(this.url, formData(data));
  }

  // 2026-12-11 «Agregar liga» / «Elegir de Drive»: url, name | drive_file_id, el destino, category_id, visible_to_client
  link(data) {
    return axios.post(`${this.url}/link`, data);
  }

  // data: category_id, case_ticket_id (mover), visible_to_client
  change(id, data) {
    return axios.patch(`${this.url}/${id}`, data);
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  // «Guardar en el expediente» desde un mensaje de la conversación
  fromMessage(messageId, data = {}) {
    return axios.post(`${this.url}/from_message`, {
      message_id: messageId,
      ...data,
    });
  }
}

export default new ClientFilesAPI();

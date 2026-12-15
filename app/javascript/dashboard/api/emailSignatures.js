/* global axios */
// Catálogos › Firmas de correo (EmailSignaturesController).
import ApiClient from './ApiClient';

const form = data => {
  const body = new FormData();
  Object.entries(data).forEach(([key, value]) => {
    if (value === null || value === undefined) return;
    const plain =
      typeof value === 'object' && !(value instanceof Blob)
        ? JSON.stringify(value)
        : value;
    body.append(key, plain);
  });
  return body;
};

class EmailSignaturesAPI extends ApiClient {
  constructor() {
    super('email_signatures', { accountScoped: true });
  }

  list() {
    return axios.get(this.url);
  }

  // data: { name, layout, color, principal, data, image, banner, remove_image, remove_banner }
  save(id, data) {
    return id
      ? axios.patch(`${this.url}/${id}`, form(data))
      : axios.post(this.url, form(data));
  }

  // Lo que está en pantalla, sin guardar → { html }.
  preview(data) {
    return axios.post(`${this.url}/preview`, data);
  }

  duplicate(id) {
    return axios.post(`${this.url}/${id}/duplicate`);
  }

  // replacement: 'none' o el id de otra (si la usa alguna campaña, es obligatorio).
  remove(id, replacement) {
    return axios.delete(`${this.url}/${id}`, { params: { replacement } });
  }
}

export default new EmailSignaturesAPI();

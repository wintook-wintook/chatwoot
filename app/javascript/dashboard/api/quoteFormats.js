/* global axios */
// Cotizaciones › Formatos — los formatos de la empresa, sus datos (encabezado) y la vista previa.
import ApiClient from './ApiClient';

class QuoteFormatsAPI extends ApiClient {
  constructor() {
    super('quote_formats', { accountScoped: true });
  }

  list() {
    return axios.get(this.url);
  }

  // quote_format: { name, is_default, settings }
  save(format, id = null) {
    return id
      ? axios.patch(`${this.url}/${id}`, { quote_format: format })
      : axios.post(this.url, { quote_format: format });
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  duplicate(id, params = {}) {
    return axios.post(`${this.url}/${id}/duplicate`, params);
  }

  // El .json del formato para llevarlo a otra cuenta (Blob). params: { settings, name, logo, company }
  exportFormat(id, params) {
    return axios.post(`${this.url}/${id}/export`, params, {
      responseType: 'blob',
    });
  }

  // Crea un formato nuevo con el .json → { ...lista, imported_id }
  importFormat(file) {
    const data = new FormData();
    data.append('file', file);
    return axios.post(`${this.url}/import`, data);
  }

  uploadLogo(id, file) {
    const data = new FormData();
    data.append('logo', file);
    return axios.post(`${this.url}/${id}/logo`, data);
  }

  removeLogo(id) {
    return axios.delete(`${this.url}/${id}/logo`);
  }

  saveCompany(company) {
    return axios.patch(`${this.url}/company`, { company });
  }

  uploadCompanyLogo(file) {
    const data = new FormData();
    data.append('logo', file);
    return axios.post(`${this.url}/company_logo`, data);
  }

  removeCompanyLogo() {
    return axios.delete(`${this.url}/company_logo`);
  }

  // Lo que está en pantalla, sin guardar → { html }
  preview(settings, id = null) {
    return axios.post(`${this.url}/preview`, { settings, id });
  }

  // Lo mismo, como PDF por hojas (Blob).
  pdfPreview(settings, id = null) {
    return axios.post(
      `${this.url}/pdf_preview`,
      { settings, id },
      { responseType: 'blob' }
    );
  }
}

export default new QuoteFormatsAPI();

/* global axios */
// Campaña con Vendedor IA (Motor 2.0): la pantalla nueva. Pausar y reanudar son los de trackingCampaigns.
import ApiClient from './ApiClient';

// Las consultas GET llevan `_` (la hora) para que ninguna caché intermedia (Cloudflare, navegador) conteste con una
// respuesta vieja: pasaba con las opciones y con la campaña al editarla (se guardaba como nueva).
const fresh = (params = {}) => ({ params: { ...params, _: Date.now() } });

class Motor2CampaignsAPI extends ApiClient {
  constructor() {
    super('motor2_campaigns', { accountScoped: true });
  }

  show(id) {
    return axios.get(`${this.url}/${id}`, fresh());
  }

  // Ojo: no puede llamarse options() — ApiClient guarda su configuración en this.options y tapaba el método
  // (la pantalla tronaba al abrir: no salían vendedores ni canales y al editar se creaba otra campaña).
  formOptions() {
    return axios.get(`${this.url}/options`, fresh());
  }

  preview(body) {
    return axios.post(`${this.url}/preview`, body);
  }

  // «Descargar lista»: lo filtrado de «A quién» en CSV.
  previewCsv(body) {
    return axios.post(`${this.url}/preview_csv`, body, {
      responseType: 'blob',
    });
  }

  test(body) {
    return axios.post(`${this.url}/test`, body);
  }

  // «Casos»: la lista de pruebas de la campaña en pantalla y correr una (TrackingCampaigns::Motor2Cases).
  cases(body) {
    return axios.post(`${this.url}/cases`, body);
  }

  runCase(body) {
    return axios.post(`${this.url}/run_case`, body);
  }

  testEmail(body) {
    return axios.post(`${this.url}/test_email`, body);
  }

  // Lista fría de correos (CSV) a una campaña Guardada.
  uploadList(id, file, name, cleanupDays) {
    const data = new FormData();
    data.append('file', file);
    if (name) data.append('name', name);
    data.append('cleanup_days', cleanupDays || 30);
    return axios.post(`${this.url}/${id}/list`, data);
  }

  check(id) {
    return axios.get(`${this.url}/${id}/check`, fresh());
  }

  launch(id) {
    return axios.post(`${this.url}/${id}/launch`);
  }

  results(id) {
    return axios.get(`${this.url}/${id}/results`, fresh());
  }

  // error: solo los de ese motivo («Falló el envío»).
  contacts(id, group, error) {
    return axios.get(`${this.url}/${id}/contacts`, fresh({ group, error }));
  }

  contactsCsv(id, group, error) {
    return axios.get(`${this.url}/${id}/contacts_csv`, {
      params: { group, error },
      responseType: 'blob',
    });
  }

  // «Mandar ya» los que esperan por la regla de un mensaje de campañas cada 24 h.
  sendNow(id) {
    return axios.post(`${this.url}/${id}/send_now`);
  }

  insights(id) {
    return axios.post(`${this.url}/${id}/insights`);
  }

  followUp(id, group, name) {
    return axios.post(`${this.url}/${id}/follow_up`, { group, name });
  }

  // inboxId: la bandeja de la copia (otro canal); sin ella, la misma.
  duplicate(id, inboxId) {
    return axios.post(
      `${this.url}/${id}/duplicate`,
      inboxId ? { inbox_id: inboxId } : {}
    );
  }

  // «Simular»: la campaña completa para un contacto, sin mandar nada.
  simulate(id, contactId) {
    return axios.post(`${this.url}/${id}/simulate`, { contact_id: contactId });
  }

  // «Prueba real»: a los contactos de prueba, con los toques cada pocos minutos.
  testRun(id) {
    return axios.get(`${this.url}/${id}/test_run`, fresh());
  }

  startTestRun(id, recipients, everyMinutes) {
    return axios.post(`${this.url}/${id}/test_run`, {
      recipients,
      every_minutes: everyMinutes,
    });
  }

  stopTestRun(id) {
    return axios.delete(`${this.url}/${id}/test_run`);
  }

  // «Redactar con Dali» (Motor2Campaigns::CopiesController): { target, number, tone, length, instruction, current }.
  copy(id, params) {
    return axios.post(`${this.url}/${id}/copy`, params);
  }

  // «Imágenes y archivos de esta campaña» (Motor2Campaigns::FilesController).
  files(id) {
    return axios.get(`${this.url}/${id}/files`, fresh());
  }

  // moment: cuándo va de entrada (first | interest | ask | confirm | email: en un correo, no en la plática); sin él, se marca después.
  uploadFile(id, file, about, moment) {
    const data = new FormData();
    data.append('file', file);
    if (about) data.append('about', about);
    if (moment) data.append(moment, 'true');
    return axios.post(`${this.url}/${id}/files`, data);
  }

  // Ofrecer · «No está en el Catálogo»: el flyer va con el primer correo; en WhatsApp el primer mensaje es la plantilla
  // y no lo lleva, así que también «Cuando muestre interés».
  uploadFlyer(id, file, about) {
    const data = new FormData();
    data.append('file', file);
    data.append('about', about);
    data.append('first', 'true');
    data.append('interest', 'true');
    return axios.post(`${this.url}/${id}/files`, data);
  }

  // Ofrecer: «Leer el flyer con IA» (TrackingCampaigns::FlyerReader) → { flyer }. No guarda.
  readFlyer(id, fileId) {
    return axios.post(`${this.url}/${id}/files/${fileId}/read`);
  }

  // Ofrecer: lo que no está en el Catálogo se graba como «No catalogado» → { catalog_item }.
  offerItem(params) {
    return axios.post(`${this.url}/offer_item`, params);
  }

  // Ofrecer: la foto del producto del Catálogo como imagen de la campaña.
  attachProductPhoto(id, catalogItemId) {
    return axios.post(`${this.url}/${id}/files`, {
      catalog_item_id: catalogItemId,
    });
  }

  updateFile(id, fileId, rules) {
    return axios.patch(`${this.url}/${id}/files/${fileId}`, { rules });
  }

  // «Reemplazar archivo»: otro archivo en el mismo lugar (su descripción y cuándo va se quedan).
  replaceFile(id, fileId, file) {
    const data = new FormData();
    data.append('file', file);
    return axios.patch(`${this.url}/${id}/files/${fileId}`, data);
  }

  removeFile(id, fileId) {
    return axios.delete(`${this.url}/${id}/files/${fileId}`);
  }
}

export default new Motor2CampaignsAPI();

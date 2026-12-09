/* global axios */
// «Cómo habla tu empresa»: base común de Seguimiento IA y Agentes listos.
import ApiClient from './ApiClient';

class AiVoiceAPI extends ApiClient {
  constructor() {
    super('ai_voice', { accountScoped: true });
  }

  // business: los datos del negocio de la cuenta (también los usa el Motor 2.0).
  // format: «Formato de los mensajes» (2026-12-09).
  // guided: «Plática guiada» de los agentes listos (true/false).
  update(voice, business, format, guided) {
    const body = { voice };
    if (business) body.business = business;
    if (format) body.message_format = format;
    if (guided !== undefined) body.guided = guided;
    return axios.patch(this.url, body);
  }

  // Mensaje de ejemplo con lo del formulario (sin guardar ni mandar nada), con su formato.
  preview(voice, kind, format) {
    return axios.post(`${this.url}/preview`, {
      voice,
      kind,
      message_format: format,
    });
  }

  // «Armarlo con Dali»: lee las indicaciones del formato y acomoda los combos (no guarda).
  formatSuggest(notes, format) {
    return axios.post(`${this.url}/format_suggest`, {
      notes,
      message_format: format,
    });
  }
}

export default new AiVoiceAPI();

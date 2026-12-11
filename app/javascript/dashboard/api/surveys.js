/* global axios */
// Plan-Encuestas — catálogo, disparadores, respuestas, mandar a mano y resultados.
import ApiClient from './ApiClient';

class SurveysAPI extends ApiClient {
  constructor() {
    super('surveys', { accountScoped: true });
  }

  // { surveys, presets, events, can_edit, settings }
  list() {
    return axios.get(this.url);
  }

  create(survey) {
    return axios.post(this.url, { survey });
  }

  createFromPreset(preset, withTrigger = true) {
    return axios.post(this.url, { preset, with_trigger: withTrigger });
  }

  update(id, survey) {
    return axios.patch(`${this.url}/${id}`, { survey });
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  saveTriggers(id, triggers) {
    return axios.put(`${this.url}/${id}/triggers`, { triggers });
  }

  saveSettings(settings) {
    return axios.patch(`${this.url}/settings`, { settings });
  }

  // --- respuestas ---
  responses(params) {
    return axios.get(this.url.replace(/surveys$/, 'survey_responses'), {
      params,
    });
  }

  // Entrevista: la llena el equipo con el cliente.
  answer({ surveyId, contactId, caseTicketId, answers }) {
    return axios.post(this.url.replace(/surveys$/, 'survey_responses'), {
      survey_id: surveyId,
      contact_id: contactId,
      case_ticket_id: caseTicketId,
      answers,
    });
  }

  // → { url, status, channel }; send=false solo da la liga para copiarla.
  invite({ surveyId, contactId, caseTicketId, send }) {
    return axios.post(
      `${this.url.replace(/surveys$/, 'survey_responses')}/invite`,
      {
        survey_id: surveyId,
        contact_id: contactId,
        case_ticket_id: caseTicketId,
        send,
      }
    );
  }

  // 2026-12-08: el diagnóstico con IA de todo lo que ha contestado un cliente (Surveys::ContactDiagnosis).
  diagnose(contactId) {
    return axios.post(
      `${this.url.replace(/surveys$/, 'survey_responses')}/diagnosis`,
      { contact_id: contactId }
    );
  }

  results(params) {
    return axios.get(
      `${this.url.replace(/surveys$/, 'survey_responses')}/results`,
      { params }
    );
  }
}

export default new SurveysAPI();

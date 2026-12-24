/* global axios */

import PortalsAPI from './portals';

// Centro de ayuda · Comunidad (F2): moderación de comentarios de un portal.
class PortalCommentsAPI extends PortalsAPI {
  constructor() {
    super('comments', { accountScoped: true });
  }

  get({ portalSlug, status, page }) {
    return axios.get(`${this.url}/${portalSlug}/comments`, {
      params: { status, page },
    });
  }

  feedbacks({ portalSlug }) {
    return axios.get(`${this.url}/${portalSlug}/article_feedbacks`);
  }

  // F6: reporte del chat del portal.
  chatQuestions({ portalSlug, view, page }) {
    return axios.get(`${this.url}/${portalSlug}/chat_questions`, {
      params: { view, page },
    });
  }

  // Soporte eficiente E3: las pláticas completas, para el equipo.
  chats({ portalSlug, ...params }) {
    return axios.get(`${this.url}/${portalSlug}/chats`, { params });
  }

  chat({ portalSlug, id }) {
    return axios.get(`${this.url}/${portalSlug}/chats/${id}`);
  }

  // Soporte eficiente F3: cómo terminaron las revisiones de Dali.
  supportReport({ portalSlug, days }) {
    return axios.get(`${this.url}/${portalSlug}/support_report`, {
      params: { days },
    });
  }

  reviewChatQuestion({ portalSlug, id }) {
    return axios.patch(`${this.url}/${portalSlug}/chat_questions/${id}`);
  }

  moderate({ portalSlug, commentId, status, solution }) {
    return axios.patch(`${this.url}/${portalSlug}/comments/${commentId}`, {
      status,
      solution,
    });
  }
}

export default new PortalCommentsAPI();

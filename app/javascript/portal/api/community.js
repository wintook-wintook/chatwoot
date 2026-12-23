import axios from 'axios';

// Centro de ayuda · Comunidad (F1): comentarios del artículo e identidad por correo.
const base = portalSlug => `/hc/${encodeURIComponent(portalSlug)}`;

export default {
  list(portalSlug, articleSlug) {
    return axios.get(
      `${base(portalSlug)}/articles/${encodeURIComponent(articleSlug)}/comments`
    );
  },
  create(portalSlug, articleSlug, { kind, body, parentId }) {
    return axios.post(
      `${base(portalSlug)}/articles/${encodeURIComponent(
        articleSlug
      )}/comments`,
      { kind, body, parent_id: parentId || undefined }
    );
  },
  vote(portalSlug, articleSlug, commentId) {
    return axios.post(
      `${base(portalSlug)}/articles/${encodeURIComponent(
        articleSlug
      )}/comments/${commentId}/vote`
    );
  },
  feedback(portalSlug, articleSlug, { value, reason }) {
    return axios.post(
      `${base(portalSlug)}/articles/${encodeURIComponent(
        articleSlug
      )}/feedback`,
      { value, reason }
    );
  },
  requestCode(portalSlug, { name, email }) {
    return axios.post(`${base(portalSlug)}/community/code`, { name, email });
  },
  verifyCode(portalSlug, { name, email, code }) {
    return axios.post(`${base(portalSlug)}/community/verify`, {
      name,
      email,
      code,
    });
  },
  // F5: chat con IA del portal.
  chat(portalSlug) {
    return axios.get(`${base(portalSlug)}/chat`);
  },
  ask(portalSlug, question, articleSlug) {
    // tz: la zona del navegador, para las horas de la revisión de soporte (agente de soporte F9).
    let tz;
    try {
      tz = Intl.DateTimeFormat().resolvedOptions().timeZone;
    } catch (e) {
      tz = undefined;
    }
    return axios.post(`${base(portalSlug)}/chat/messages`, {
      question,
      article_slug: articleSlug || undefined,
      tz,
    });
  },
  rateAnswer(portalSlug, messageId, { value, reason }) {
    return axios.post(`${base(portalSlug)}/chat/messages/${messageId}/rating`, {
      value,
      reason,
    });
  },
  retryAnswer(portalSlug, messageId, articleSlug) {
    return axios.post(`${base(portalSlug)}/chat/messages/${messageId}/retry`, {
      article_slug: articleSlug || undefined,
    });
  },
  restartChat(portalSlug) {
    return axios.post(`${base(portalSlug)}/chat/restart`);
  },
  // De qué empresa se habla (docs/soporte_eficiente_plan.md F1).
  changeCompany(portalSlug, accountId) {
    return axios.post(`${base(portalSlug)}/chat/company`, {
      account_id: accountId,
    });
  },
  // Agente de soporte · F23: «Arreglar» / «Deshacer» de una tarjeta (solo va el id y la opción; la ficha no sale).
  confirmFix(portalSlug, messageId, fixId, choice) {
    let tz;
    try {
      tz = Intl.DateTimeFormat().resolvedOptions().timeZone;
    } catch (e) {
      tz = undefined;
    }
    return axios.post(
      `${base(portalSlug)}/chat/messages/${messageId}/fixes/${fixId}/confirm`,
      { choice: choice || undefined, tz }
    );
  },
  undoFix(portalSlug, messageId, fixId) {
    return axios.post(
      `${base(portalSlug)}/chat/messages/${messageId}/fixes/${fixId}/undo`
    );
  },
  forget(portalSlug) {
    return axios.delete(`${base(portalSlug)}/community/identity`);
  },
};

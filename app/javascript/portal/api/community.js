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
  // chatId: una plática de su historial; sin él, la de las últimas 24 h.
  chat(portalSlug, chatId) {
    return axios.get(`${base(portalSlug)}/chat`, {
      params: { chat_id: chatId || undefined },
    });
  },
  ask(portalSlug, question, articleSlug, chatId) {
    // tz: la zona del navegador, para las horas de la revisión de soporte (agente de soporte F9).
    let tz;
    try {
      tz = Intl.DateTimeFormat().resolvedOptions().timeZone;
    } catch (e) {
      tz = undefined;
    }
    return axios.post(`${base(portalSlug)}/chat/messages`, {
      question,
      chat_id: chatId || undefined,
      article_slug: articleSlug || undefined,
      tz,
    });
  },
  // Se cortó la conexión al preguntar (docs/dali_registros_plan.md L1): cuándo y cómo quedó, nunca lo que se escribió.
  connectionLost(portalSlug, { chatId, secondsAgo, outcome }) {
    return axios.post(`${base(portalSlug)}/chat/connection_lost`, {
      chat_id: chatId || undefined,
      seconds_ago: secondsAgo,
      outcome,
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
  restartChat(portalSlug, chatId) {
    return axios.post(`${base(portalSlug)}/chat/restart`, {
      chat_id: chatId || undefined,
    });
  },
  // Historial de quien pregunta (docs/soporte_eficiente_plan.md E2).
  chatHistory(portalSlug, { query, page }) {
    return axios.get(`${base(portalSlug)}/chat/history`, {
      params: { q: query || undefined, page },
    });
  },
  renameChat(portalSlug, chatId, title) {
    return axios.patch(`${base(portalSlug)}/chat/history/${chatId}`, { title });
  },
  hideChat(portalSlug, chatId) {
    return axios.delete(`${base(portalSlug)}/chat/history/${chatId}`);
  },
  // Dali Soporte por canales (docs/dali_soporte_canales_plan.md C1): vincular tu WhatsApp, Telegram…
  chatChannels(portalSlug) {
    return axios.get(`${base(portalSlug)}/chat/channels`);
  },
  channelCode(portalSlug) {
    return axios.post(`${base(portalSlug)}/chat/channels/code`);
  },
  unlinkChannel(portalSlug, linkId) {
    return axios.delete(`${base(portalSlug)}/chat/channels/${linkId}`);
  },
  // De qué empresa se habla (docs/soporte_eficiente_plan.md F1).
  changeCompany(portalSlug, accountId, chatId) {
    return axios.post(`${base(portalSlug)}/chat/company`, {
      account_id: accountId,
      chat_id: chatId || undefined,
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
  // Test del canal: action = start | check | cancel
  channelTest(portalSlug, messageId, action) {
    return axios.post(
      `${base(portalSlug)}/chat/messages/${messageId}/channel_test/${action}`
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

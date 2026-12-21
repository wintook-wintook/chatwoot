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
    return axios.post(`${base(portalSlug)}/chat/messages`, {
      question,
      article_slug: articleSlug || undefined,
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
  forget(portalSlug) {
    return axios.delete(`${base(portalSlug)}/community/identity`);
  },
};

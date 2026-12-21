/* global axios */

import PortalsAPI from './portals';

// Artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F0): pestaña «Foro» del portal.
class PortalForumAPI extends PortalsAPI {
  get(portalSlug) {
    return axios.get(`${this.url}/${portalSlug}/forum`);
  }

  save(portalSlug, forum) {
    return axios.patch(`${this.url}/${portalSlug}/forum`, { forum });
  }

  test(portalSlug, { url, apiKey, apiUsername }) {
    return axios.post(`${this.url}/${portalSlug}/forum/test`, {
      url,
      api_key: apiKey,
      api_username: apiUsername,
    });
  }
}

export default new PortalForumAPI();

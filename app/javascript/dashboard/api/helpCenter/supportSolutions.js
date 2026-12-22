/* global axios */

import PortalsAPI from './portals';

// Agente de soporte · F12 (docs/agente_soporte_plan.md §7): «Soluciones» del Centro de ayuda de Dali.
class SupportSolutionsAPI extends PortalsAPI {
  constructor() {
    super('support_solutions', { accountScoped: true });
  }

  get({ portalSlug, view, page }) {
    return axios.get(`${this.url}/${portalSlug}/support_solutions`, {
      params: { view, page },
    });
  }

  decide({ portalSlug, id, decision, title, steps }) {
    return axios.patch(`${this.url}/${portalSlug}/support_solutions/${id}`, {
      decision,
      title,
      steps,
    });
  }
}

export default new SupportSolutionsAPI();

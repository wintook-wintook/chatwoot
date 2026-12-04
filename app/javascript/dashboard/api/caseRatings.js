/* global axios */
// Informes › Calificaciones (Plan-Organizador-Sectores F1.5).
import ApiClient from './ApiClient';

class CaseRatingsAPI extends ApiClient {
  constructor() {
    super('case_ratings', { accountScoped: true });
  }

  report(month) {
    return axios.get(this.url, { params: { month } });
  }
}

export default new CaseRatingsAPI();

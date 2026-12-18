/* global axios */
// Academia Kontrolya — «Mi capacitación» (Inicio): módulos, ejercicios y Cliente de práctica.
// El servidor (Academy::Board) revisa con los datos de verdad si ya hizo cada ejercicio.
import ApiClient from './ApiClient';

class AcademyAPI extends ApiClient {
  constructor() {
    super('academy', { accountScoped: true });
  }

  // tz: para contar «hoy» en el objetivo diario.
  get() {
    const tz = Intl.DateTimeFormat().resolvedOptions().timeZone;
    return axios.get(this.url, { params: { tz } });
  }

  // El texto de una lección (solo sus secciones de la guía).
  lesson(moduleKey, stepKey) {
    return axios.get(`${this.url}/steps/${moduleKey}/${stepKey}/lesson`);
  }

  // Objetivo diario: 15, 30, 60, 120 o 240 minutos.
  setGoal(minutes) {
    const tz = Intl.DateTimeFormat().resolvedOptions().timeZone;
    return axios.patch(`${this.url}/goal`, { minutes, tz });
  }

  // «Leer» (lección) o «Hazlo» (ejercicio: desde aquí cuenta lo que haga).
  start(moduleKey, stepKey) {
    return axios.post(`${this.url}/steps/${moduleKey}/${stepKey}/start`);
  }

  // «Revisar» → { step, found, message }
  check(moduleKey, stepKey) {
    return axios.post(`${this.url}/steps/${moduleKey}/${stepKey}/check`);
  }

  // «Así me sirve» en un paso de configuración (undo: deshacerlo).
  confirm(moduleKey, stepKey, undo = false) {
    return axios.post(`${this.url}/steps/${moduleKey}/${stepKey}/confirm`, {
      undo,
    });
  }

  // Novedades (2026-12-16): { version, pending, important, versions }
  news() {
    return axios.get(`${this.url}/news`);
  }

  // «Ya lo vi» en una novedad.
  seen(moduleKey, stepKey) {
    return axios.post(`${this.url}/steps/${moduleKey}/${stepKey}/seen`);
  }

  // «Marcar todas como vistas».
  seenAll() {
    return axios.post(`${this.url}/news/seen`);
  }

  guide(key) {
    return axios.get(`${this.url}/guides/${key}`);
  }

  createPractice() {
    return axios.post(`${this.url}/practice`);
  }

  deletePractice() {
    return axios.delete(`${this.url}/practice`);
  }
}

export default new AcademyAPI();

/* global axios */
// Tablero de control (Plan-Informes-BI, 2026-12-11): Informes › Tableros de control, el detalle de cada indicador, lo
// que proponen sus indicadores, «Lo que pediste y no hay» y Dali · Constructor › Tableros. Cada número lo calcula el
// servidor (Bi::Query) con los permisos de quien lo abre.
import ApiClient from './ApiClient';

const tz = () => Intl.DateTimeFormat().resolvedOptions().timeZone;

class ControlBoardsAPI extends ApiClient {
  constructor() {
    super('control_boards', { accountScoped: true });
  }

  sibling(resource) {
    return `${this.baseUrl()}/${resource}`;
  }

  // { boards, templates (Administrador), proposals, admin, periods }
  list() {
    return axios.get(this.url, { params: { tz: tz() } });
  }

  // El dashboard generado: { board, areas: [{ key, color, indicators }], color, proposals }
  board(id, params = {}) {
    return axios.get(`${this.url}/${id}`, { params: { ...params, tz: tz() } });
  }

  exportUrl(id, params = {}) {
    const query = new URLSearchParams({ ...params, tz: tz() }).toString();
    return `${this.url}/${id}/export?${query}`;
  }

  exportFile(id, params = {}) {
    return axios.get(`${this.url}/${id}/export`, {
      params: { ...params, tz: tz() },
      responseType: 'blob',
    });
  }

  createBoard(data) {
    return axios.post(this.url, { ...data, tz: tz() });
  }

  updateBoard(id, data) {
    return axios.patch(`${this.url}/${id}`, data);
  }

  // El acomodo del Constructor: { sections: [{ key, name }], items: [{ id, section, pinned, size }] } en orden.
  layout(id, data) {
    return axios.patch(`${this.url}/${id}/layout`, data);
  }

  removeBoard(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  // ── Indicadores ──
  metrics() {
    return axios.get(`${this.sibling('control_board_indicators')}/metrics`);
  }

  indicator(id, params = {}) {
    return axios.get(`${this.sibling('control_board_indicators')}/${id}`, {
      params: { ...params, tz: tz() },
    });
  }

  preview(spec, control) {
    return axios.post(`${this.sibling('control_board_indicators')}/preview`, {
      spec,
      control,
      tz: tz(),
    });
  }

  suggestGoal(spec) {
    return axios.post(
      `${this.sibling('control_board_indicators')}/suggest_goal`,
      { spec, tz: tz() }
    );
  }

  createIndicator(data) {
    return axios.post(this.sibling('control_board_indicators'), data);
  }

  updateIndicator(id, data) {
    return axios.patch(
      `${this.sibling('control_board_indicators')}/${id}`,
      data
    );
  }

  removeIndicator(id) {
    return axios.delete(`${this.sibling('control_board_indicators')}/${id}`);
  }

  reorder(ids) {
    return axios.post(`${this.sibling('control_board_indicators')}/reorder`, {
      ids,
    });
  }

  // ── Lo que proponen los indicadores ──
  interventions(params = {}) {
    return axios.get(this.sibling('bi_interventions'), { params });
  }

  approve(id) {
    return axios.post(`${this.sibling('bi_interventions')}/${id}/approve`);
  }

  reject(id) {
    return axios.post(`${this.sibling('bi_interventions')}/${id}/reject`);
  }

  // ── Lo que pediste y no hay ──
  requests(params = {}) {
    return axios.get(this.sibling('bi_requests'), { params });
  }

  updateRequest(id, status) {
    return axios.patch(`${this.sibling('bi_requests')}/${id}`, { status });
  }

  // ── Dali · Constructor › Tableros ──
  builder() {
    return axios.get(this.sibling('control_board_builder'), {
      params: { tz: tz() },
    });
  }

  builderSend(content) {
    return axios.post(`${this.sibling('control_board_builder')}/messages`, {
      content,
      tz: tz(),
    });
  }

  builderDraft(draft) {
    return axios.patch(`${this.sibling('control_board_builder')}/draft`, {
      draft,
      tz: tz(),
    });
  }

  builderSave(data) {
    return axios.post(`${this.sibling('control_board_builder')}/save`, {
      ...data,
      tz: tz(),
    });
  }

  builderReset() {
    return axios.post(`${this.sibling('control_board_builder')}/reset`);
  }
}

export default new ControlBoardsAPI();

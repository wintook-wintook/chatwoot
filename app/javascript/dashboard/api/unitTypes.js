/* global axios */
// Plan-Venta-Unidades U1 — Catálogos › Tipos de unidad.
import ApiClient from './ApiClient';

class UnitTypesAPI extends ApiClient {
  constructor() {
    super('unit_types', { accountScoped: true });
  }

  // { unit_types, presets, can_edit }
  list() {
    return axios.get(this.url);
  }

  create(data) {
    return axios.post(this.url, { unit_type: data });
  }

  // Agrega una plantilla (car | lot | property | machinery) como tipo de unidad.
  addPreset(preset) {
    return axios.post(this.url, { preset });
  }

  update(id, data) {
    return axios.patch(`${this.url}/${id}`, { unit_type: data });
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }
}

export default new UnitTypesAPI();

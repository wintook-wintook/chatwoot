/* global axios */
// Plan-Servicio-Taller-Equipos — Catálogos › Tipos de equipo y «Activar taller».
import ApiClient from './ApiClient';

class EquipmentTypesAPI extends ApiClient {
  constructor() {
    super('equipment_types', { accountScoped: true });
  }

  // { equipment_types, presets, workshop: { case_type_id, name } | null, can_edit }
  list() {
    return axios.get(this.url);
  }

  create(data) {
    return axios.post(this.url, { equipment_type: data });
  }

  // Agrega una plantilla (vehicle | machinery | computer) como tipo de equipo.
  addPreset(preset) {
    return axios.post(this.url, { preset });
  }

  update(id, data) {
    return axios.patch(`${this.url}/${id}`, { equipment_type: data });
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  setup() {
    return axios.post(`${this.url}/setup`);
  }
}

export default new EquipmentTypesAPI();

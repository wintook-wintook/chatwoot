/* global axios */
// Plan-Venta-Unidades U1 — Ventas › Inventario de unidades.
import ApiClient from './ApiClient';

class InventoryUnitsAPI extends ApiClient {
  constructor() {
    super('inventory_units', { accountScoped: true });
  }

  // params: unit_type_id, status ('available,reserved'), q, price { min, max }, fields { year: { min } }, sort, page
  // → { inventory_units, total, page, per_page, counts, can_edit }
  list(params) {
    return axios.get(this.url, { params });
  }

  create(data) {
    return axios.post(this.url, { inventory_unit: data });
  }

  update(id, data) {
    return axios.patch(`${this.url}/${id}`, { inventory_unit: data });
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  addPhotos(id, files) {
    const form = new FormData();
    files.forEach(file => form.append('photos[]', file));
    return axios.post(`${this.url}/${id}/photos`, form);
  }

  removePhoto(id, photoId) {
    return axios.delete(`${this.url}/${id}/photos/${photoId}`);
  }

  coverPhoto(id, photoId) {
    return axios.post(`${this.url}/${id}/photos/${photoId}/cover`);
  }

  // Excel (.xlsx) con las unidades, o la plantilla vacía con las columnas del tipo.
  exportXlsx(unitTypeId) {
    return axios.get(
      `${this.url}/export?unit_type_id=${unitTypeId}&format_type=xlsx`,
      { responseType: 'blob' }
    );
  }

  // Excel o CSV. mapping { índice: destino }: lo que el usuario eligió para cada columna. preview: no guarda.
  // → { created, updated, skipped, errors: [{ line, error }], warnings, [preview] columns, targets, rows }
  importFile(unitTypeId, file, { mapping = null, preview = false } = {}) {
    const form = new FormData();
    form.append('unit_type_id', unitTypeId);
    form.append('file', file);
    if (mapping) form.append('mapping', JSON.stringify(mapping));
    if (preview) form.append('preview', 'true');
    return axios.post(`${this.url}/import`, form);
  }
}

export default new InventoryUnitsAPI();

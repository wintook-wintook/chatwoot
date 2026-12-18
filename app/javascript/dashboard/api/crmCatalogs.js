// CrmZeus — catálogos de organizaciones. `fetch` trae todos juntos (para el
// formulario); `resource(name)` da el ABC de uno (lookups, sellers, currencies,
// payment_terms); las ciudades se buscan y se dan de alta al vuelo.
import ApiClient from './ApiClient';

/* global axios */

class CrmCatalogsAPI extends ApiClient {
  constructor() {
    super('crm', { accountScoped: true });
  }

  // { lookups: { rating: [...], ... }, sellers, payment_terms, currencies, countries, statuses, can_admin }
  fetch(params) {
    return axios.get(`${this.url}/catalogs`, { params });
  }

  list(resource, params) {
    return axios.get(`${this.url}/${resource}`, { params });
  }

  createItem(resource, key, item) {
    return axios.post(`${this.url}/${resource}`, { [key]: item });
  }

  updateItem(resource, key, id, item) {
    return axios.patch(`${this.url}/${resource}/${id}`, { [key]: item });
  }

  deleteItem(resource, id) {
    return axios.delete(`${this.url}/${resource}/${id}`);
  }

  searchCities(params) {
    return axios.get(`${this.url}/cities`, { params });
  }

  createCity(city) {
    return axios.post(`${this.url}/cities`, { city });
  }

  // CrmZeus Q3.1 — parámetros de la cuenta ({ require_delivery_date }).
  settings() {
    return axios.get(`${this.url}/settings`);
  }

  updateSettings(settings) {
    return axios.patch(`${this.url}/settings`, { settings });
  }

  // CrmZeus S1 — sincronización desde el ERP: datos por sección, un renglón a la vez y «Desligar todo».
  syncData(scope, params) {
    return axios.get(`${this.url}/sync/${scope}`, { params });
  }

  // S2 — { classification: { name, values } } para filtrar artículos (null si el ERP no la tiene).
  syncArticleFilters() {
    return axios.get(`${this.url}/sync/articles/filters`);
  }

  syncRow(scope, section, row) {
    return axios.put(`${this.url}/sync/${scope}/${section}`, { row });
  }

  // S1 corregido — vendedores del ERP ↔ usuarios: links = [{ erp_id, user_id }].
  sellerLinks() {
    return axios.get(`${this.url}/sync/sellers`);
  }

  saveSellerLinks(links) {
    return axios.put(`${this.url}/sync/sellers`, { links });
  }

  syncUnlink() {
    return axios.post(`${this.url}/sync/unlink`);
  }
}

export default new CrmCatalogsAPI();

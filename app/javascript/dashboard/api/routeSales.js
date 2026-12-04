/* global axios */
// Venta en ruta y reparto (capacidad route_sales): flotilla, rutas, ruta de hoy, pedidos, repartos e informe.
import ApiClient from './ApiClient';

class RouteSalesAPI extends ApiClient {
  constructor() {
    super('route_day', { accountScoped: true });
  }

  get base() {
    return this.url.replace(/route_day$/, '');
  }

  fleet() {
    return axios.get(`${this.base}fleet`);
  }

  createTruck(data) {
    return axios.post(`${this.base}fleet/trucks`, data);
  }

  updateTruck(id, data) {
    return axios.patch(`${this.base}fleet/trucks/${id}`, data);
  }

  createDriver(data) {
    return axios.post(`${this.base}fleet/drivers`, data);
  }

  setDelivery(assetId, on) {
    return axios.post(`${this.base}fleet/assets/${assetId}/delivery`, { on });
  }

  resetDriverLink(id) {
    return axios.post(`${this.base}fleet/drivers/${id}/reset_link`);
  }

  routes() {
    return axios.get(`${this.base}sales_routes`);
  }

  saveRoute(route) {
    return route.id
      ? axios.patch(`${this.base}sales_routes/${route.id}`, route)
      : axios.post(`${this.base}sales_routes`, route);
  }

  deleteRoute(id) {
    return axios.delete(`${this.base}sales_routes/${id}`);
  }

  day(params = {}) {
    return axios.get(this.url, { params });
  }

  addVisit(contactId) {
    return axios.post(`${this.url}/visits`, { contact_id: contactId });
  }

  noSale(visitId, reason, userId) {
    return axios.post(`${this.url}/visits/${visitId}/no_sale`, {
      reason,
      user_id: userId,
    });
  }

  catalog() {
    return axios.get(`${this.url}/catalog`);
  }

  order(data) {
    return axios.post(`${this.url}/orders`, data);
  }

  orders(params = {}) {
    return axios.get(`${this.base}route_orders`, { params });
  }

  cancelOrder(id) {
    return axios.post(`${this.base}route_orders/${id}/cancel`);
  }

  runs(params = {}) {
    return axios.get(`${this.base}delivery_runs`, { params });
  }

  run(id) {
    return axios.get(`${this.base}delivery_runs/${id}`);
  }

  createRun(data) {
    return axios.post(`${this.base}delivery_runs`, data);
  }

  markStop(runId, stopId, data) {
    return axios.patch(
      `${this.base}delivery_runs/${runId}/stops/${stopId}`,
      data
    );
  }

  sendLink(runId) {
    return axios.post(`${this.base}delivery_runs/${runId}/send_link`);
  }

  settle(runId, cashCounted, force = false) {
    return axios.post(`${this.base}delivery_runs/${runId}/settle`, {
      cash_counted: cashCounted,
      force,
    });
  }

  report(params = {}) {
    return axios.get(`${this.base}route_sales_report`, { params });
  }
}

export default new RouteSalesAPI();

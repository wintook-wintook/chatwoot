/* global axios */
// Ventas › Control de viáticos (capacidad travel_expenses).
import ApiClient from './ApiClient';

class TravelExpensesAPI extends ApiClient {
  constructor() {
    super('travel_expenses', { accountScoped: true });
  }

  list(params = {}) {
    return axios.get(this.url, { params });
  }

  // FormData: user_id|contact_id, spent_on, category, amount, invoice, note, customer_asset_id, receipt
  create(form) {
    return axios.post(this.url, form);
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  review(ids, decision, reason) {
    return axios.post(`${this.url}/review`, { ids, decision, reason });
  }

  reimburse(person) {
    return axios.post(`${this.url}/reimburse`, person);
  }

  people() {
    return axios.get(`${this.url}/people`);
  }

  balances() {
    return axios.get(`${this.url}/balances`);
  }

  report(params) {
    return axios.get(`${this.url}/report`, { params });
  }

  advance(data) {
    return axios.post(`${this.url}/advances`, data);
  }

  settle(id) {
    return axios.post(`${this.url}/advances/${id}/settle`);
  }
}

export default new TravelExpensesAPI();

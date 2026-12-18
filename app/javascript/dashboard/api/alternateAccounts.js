/* global axios */
// Cuentas alternas (2026-12-18): desde la principal (lista, crear, editar, borrar) y, dentro de la alterna, la entrada
// con su rol. Con el id de la cuenta explícito: el selector trabaja con la principal aunque la ruta sea de otra cuenta.
const base = accountId => `/api/v1/accounts/${accountId}`;

export default {
  listFor(accountId) {
    return axios.get(`${base(accountId)}/alternate_accounts`);
  },
  createFor(accountId, data) {
    return axios.post(`${base(accountId)}/alternate_accounts`, data);
  },
  updateFor(accountId, id, data) {
    return axios.patch(`${base(accountId)}/alternate_accounts/${id}`, data);
  },
  deleteFor(accountId, id, confirmName) {
    return axios.delete(`${base(accountId)}/alternate_accounts/${id}`, {
      params: { confirm_name: confirmName },
    });
  },
  entryStatus(alternateId) {
    return axios.get(`${base(alternateId)}/alternate_entry`);
  },
  enter(alternateId, role) {
    return axios.post(`${base(alternateId)}/alternate_entry`, { role });
  },
};

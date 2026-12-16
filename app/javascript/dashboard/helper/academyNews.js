// Novedades de Kontrolya (2026-12-16) — estado compartido: la versión, cuántas no ha visto y las importantes.
// Lo llena el megáfono de la barra de arriba (NewsButton) y lo actualiza Mi capacitación › Novedades al marcar
// «Ya lo vi»; el menú del perfil muestra la versión.
import Vue from 'vue';
import AcademyAPI from 'dashboard/api/academy';

export const newsState = Vue.observable({
  version: null,
  pending: 0,
  important: [],
});

export const setNews = data => {
  newsState.version = (data && data.version) || null;
  newsState.pending = (data && data.pending) || 0;
  newsState.important = (data && data.important) || [];
};

export const refreshNews = async () => {
  try {
    const { data } = await AcademyAPI.news();
    setNews(data);
    return data;
  } catch (_e) {
    return null;
  }
};

// «AAAA-MM-DD» de una fecha en la hora LOCAL del navegador (2026-12-03). No usar `toISOString().slice(0, 10)`: da
// la fecha en UTC y en México, después de las 18:00, ya es «mañana» (una tarea que se repite empezaba un día tarde).
export const localDateISO = (date = new Date()) => {
  const pad = n => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(
    date.getDate()
  )}`;
};

export default localDateISO;

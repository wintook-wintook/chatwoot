// Venta en ruta — «Ruta de hoy» con mala señal o sin señal a ratos (2026-12-01).
// Lo que captura el vendedor se guarda primero en el celular y se manda después, en orden. Cada pedido lleva su
// client_ref: si se reintenta, el servidor regresa el mismo pedido (no se duplica). También se guarda el día y el
// catálogo para seguir trabajando sin señal. Todo en localStorage, siempre dentro de try/catch.
const PREFIX = 'kontrolya_ruta_';

const read = (key, fallback) => {
  try {
    const raw = window.localStorage.getItem(PREFIX + key);
    return raw ? JSON.parse(raw) : fallback;
  } catch (e) {
    return fallback;
  }
};

const write = (key, value) => {
  try {
    window.localStorage.setItem(PREFIX + key, JSON.stringify(value));
  } catch (e) {
    // sin espacio o almacenamiento bloqueado: se sigue con lo que hay en memoria
  }
};

export const newRef = () =>
  window.crypto?.randomUUID?.() ||
  `${Date.now()}-${Math.random().toString(36).slice(2, 12)}`;

// Sin respuesta del servidor = no hubo señal (o se cortó): se reintenta después.
export const isNetworkError = e => !e?.response;

export const dayKey = (accountId, userId, date) =>
  `day_${accountId}_${userId || 'me'}_${date}`;

export const saveDay = (key, data) =>
  write(key, { ...data, saved_at: new Date().toISOString() });
export const loadDay = key => read(key, null);

export const saveCatalog = (accountId, items) =>
  write(`catalog_${accountId}`, { items, saved_at: new Date().toISOString() });
export const loadCatalog = accountId =>
  read(`catalog_${accountId}`, { items: [], saved_at: null });

const strip = text =>
  String(text || '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase();

// Búsqueda en el catálogo guardado: todas las palabras, sin acentos, en nombre o clave.
export const searchCatalog = (items, query, limit = 10) => {
  const words = strip(query).split(/\s+/).filter(Boolean);
  return items
    .filter(item => {
      const text = strip(`${item.name} ${item.sku || ''}`);
      return words.every(w => text.includes(w));
    })
    .slice(0, limit);
};

// La cola: [{ ref, type: 'order' | 'no_sale', accountId, payload, label, at }]
export const loadQueue = accountId =>
  read(`queue_${accountId}`, []).filter(op => op.accountId === accountId);
export const saveQueue = (accountId, queue) =>
  write(`queue_${accountId}`, queue);
export const loadFailed = accountId => read(`failed_${accountId}`, []);
export const saveFailed = (accountId, failed) =>
  write(`failed_${accountId}`, failed);

// Manda la cola en orden. Si no hay señal se detiene (queda para después); si el servidor la rechaza, pasa a
// «no se pudieron enviar» con el motivo, para que el vendedor lo vea.
export const flush = async (accountId, send) => {
  let queue = loadQueue(accountId);
  const failed = loadFailed(accountId);
  let sent = 0;
  // eslint-disable-next-line no-restricted-syntax
  for (const op of [...queue]) {
    try {
      // eslint-disable-next-line no-await-in-loop
      await send(op);
      sent += 1;
    } catch (e) {
      if (isNetworkError(e)) break;
      failed.push({ ...op, error: e.response?.data?.error || e.message });
    }
    queue = queue.filter(o => o.ref !== op.ref);
    saveQueue(accountId, queue);
  }
  saveFailed(accountId, failed);
  return { sent, queue, failed };
};

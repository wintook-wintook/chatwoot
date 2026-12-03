// Venta en ruta — utilidades de las pantallas.
export const money = value =>
  Number(value || 0).toLocaleString(undefined, {
    style: 'currency',
    currency: 'MXN',
  });

export const todayISO = () => {
  const d = new Date();
  const pad = n => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

// Días de la semana (0 domingo … 6 sábado) para las rutas.
export const WEEKDAYS = [1, 2, 3, 4, 5, 6, 0];

export const NO_SALE_REASONS = [
  'closed',
  'has_stock',
  'not_there',
  'no_money',
  'other',
];

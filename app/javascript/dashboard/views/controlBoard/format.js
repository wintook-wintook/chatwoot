// Tablero de control — cómo se lee cada número en la pantalla (el servidor manda las cifras crudas y su unidad).
import { formatMoney } from 'dashboard/helper/caseCommercial';

export const COLORS = {
  green: {
    dot: 'bg-green-500',
    text: 'text-green-700',
    soft: 'bg-green-50',
    emoji: '🟢',
  },
  yellow: {
    dot: 'bg-amber-400',
    text: 'text-amber-700',
    soft: 'bg-amber-50',
    emoji: '🟡',
  },
  red: {
    dot: 'bg-red-500',
    text: 'text-red-700',
    soft: 'bg-red-50',
    emoji: '🔴',
  },
  learning: {
    dot: 'bg-sky-400',
    text: 'text-sky-700',
    soft: 'bg-sky-50',
    emoji: '⏳',
  },
  gray: {
    dot: 'bg-slate-300',
    text: 'text-slate-500',
    soft: 'bg-slate-50',
    emoji: '⚪',
  },
};

export const colorOf = color => COLORS[color] || COLORS.gray;

const number = value =>
  Number(value).toLocaleString('es-MX', { maximumFractionDigits: 1 });

export const duration = seconds => {
  const s = Number(seconds);
  if (s < 60) return `${Math.round(s)} s`;
  if (s < 3600) return `${Math.round(s / 60)} min`;
  if (s < 86400) return `${(s / 3600).toFixed(1).replace('.0', '')} h`;
  return `${(s / 86400).toFixed(1).replace('.0', '')} días`;
};

// unit: money · count · percent · seconds · days
export const formatValue = (value, unit, currency) => {
  if (value === null || value === undefined) return '—';
  if (unit === 'money') return formatMoney(value, currency || 'MXN');
  if (unit === 'percent') return `${number(value)}%`;
  if (unit === 'seconds') return duration(value);
  if (unit === 'days') return `${number(value)} días`;
  return number(value);
};

export const shortDate = iso => {
  if (!iso) return '';
  const [y, m, d] = iso.slice(0, 10).split('-');
  return `${d}/${m}/${y.slice(2)}`;
};

export const monthLabel = iso => {
  if (!iso) return '';
  const months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];
  return months[Number(iso.slice(5, 7)) - 1];
};

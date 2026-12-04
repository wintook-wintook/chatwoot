// Plan-Organizador-Sectores F2 — textos y colores del calendario de obligaciones.

// «Cada mes, día 17» · «Cada año, 31 de marzo» · «Cada 2 meses desde enero, día 17»
export const frequencyText = (t, type) => {
  const day = type.due_day;
  const month = type.due_month ? t(`OBLIGATIONS.MONTHS.${type.due_month}`) : '';
  return t(`OBLIGATIONS.WHEN.${type.frequency}`, { day, month });
};

export const STATE_CLASSES = {
  pending:
    'bg-amber-50 text-amber-800 border-amber-200 dark:bg-amber-900/30 dark:text-amber-200',
  overdue:
    'bg-red-50 text-red-700 border-red-200 dark:bg-red-900/30 dark:text-red-200',
  done: 'bg-green-50 text-green-700 border-green-200 dark:bg-green-900/30 dark:text-green-200',
  not_applicable:
    'bg-slate-50 text-slate-500 border-slate-200 dark:bg-slate-800 dark:text-slate-400',
  missing:
    'bg-slate-50 text-slate-500 border-slate-200 dark:bg-slate-800 dark:text-slate-400',
  sent: 'bg-green-50 text-green-700 border-green-200 dark:bg-green-900/30 dark:text-green-200',
};

export const currentPeriod = (date = new Date()) =>
  `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}`;

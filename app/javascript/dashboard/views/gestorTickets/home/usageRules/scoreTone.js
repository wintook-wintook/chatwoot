// Color de un % de cumplimiento: verde (90+), ámbar (70–89), rojo (menos de 70); sin dato, gris.
export const scoreTone = score => {
  if (score === null || score === undefined) return 'none';
  if (score >= 90) return 'good';
  if (score >= 70) return 'warn';
  return 'bad';
};

// % de una regla de una persona (o del equipo): lo que está en orden de lo revisado.
export const ruleScore = check => {
  if (!check || !check.total) return null;
  const ok = check.total - Math.min(check.failing, check.total);
  return Math.round((100 * ok) / check.total);
};

export const TONE_TEXT = {
  good: 'text-green-600 dark:text-green-400',
  warn: 'text-amber-600 dark:text-amber-400',
  bad: 'text-red-600 dark:text-red-400',
  none: 'text-slate-400 dark:text-slate-500',
};

export const TONE_BAR = {
  good: 'bg-green-500',
  warn: 'bg-amber-500',
  bad: 'bg-red-500',
  none: 'bg-slate-300 dark:bg-slate-600',
};

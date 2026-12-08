// Informes (2026-12-07): los tiempos en minutos, horas o días («45 s», «12 min», «3 h 20 min», «2 días 4 h»), no
// «1 Day 3 Hr». `t` y `tc` son los de vue-i18n (claves REPORT.DURATION).
export const formatDuration = (seconds, t, tc) => {
  const total = Math.round(Number(seconds) || 0);
  if (total <= 0) return '--';
  if (total < 60) return t('REPORT.DURATION.SECONDS', { n: total });
  if (total < 3600) {
    return t('REPORT.DURATION.MINUTES', { n: Math.round(total / 60) });
  }
  if (total < 86400) {
    const h = Math.floor(total / 3600);
    const m = Math.floor((total % 3600) / 60);
    return m && h < 10
      ? t('REPORT.DURATION.HOURS_MINUTES', { h, m })
      : t('REPORT.DURATION.HOURS', { n: h });
  }
  const d = Math.floor(total / 86400);
  const h = Math.floor((total % 86400) / 3600);
  const days = tc('REPORT.DURATION.DAYS', d, { n: d });
  return h && d < 7 ? `${days} ${t('REPORT.DURATION.HOURS', { n: h })}` : days;
};

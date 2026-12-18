// Campaña por correo — «Repetir el correo anterior» en un recordatorio (TrackingCampaigns::EmailRepeats).
export const REPEAT_KINDS = ['offer', 'appointments'];

// ¿El correo n (1, 2…) repite el anterior? El primero nunca.
export const repeats = (emails, n, kind) =>
  n > 1 && REPEAT_KINDS.includes(kind) && !!(emails[n - 1] || {}).repeat;

// El número del correo que sale de verdad: el primero hacia atrás que no repite.
export const sourceOf = (emails, n, kind) =>
  repeats(emails, n, kind) ? sourceOf(emails, n - 1, kind) : n;

// Con qué asunto sale el correo n: el suyo (cualquier recordatorio, repita o no; 2026-12-18), el del que repite o el de
// la campaña.
export const subjectOf = (emails, n, kind, subject) => {
  const own = n > 1 ? ((emails[n - 1] || {}).subject || '').trim() : '';
  if (own) return own;
  if (!repeats(emails, n, kind)) return subject || '';
  return subjectOf(emails, n - 1, kind, subject);
};

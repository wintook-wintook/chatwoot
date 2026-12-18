// Campaña por correo — «Repetir el correo anterior» en un recordatorio (TrackingCampaigns::EmailRepeats).
export const REPEAT_KINDS = ['offer', 'appointments'];

// ¿El correo n (1, 2…) repite el anterior? El primero nunca.
export const repeats = (emails, n, kind) =>
  n > 1 && REPEAT_KINDS.includes(kind) && !!(emails[n - 1] || {}).repeat;

// El número del correo que sale de verdad: el primero hacia atrás que no repite.
export const sourceOf = (emails, n, kind) =>
  repeats(emails, n, kind) ? sourceOf(emails, n - 1, kind) : n;

// Con qué asunto sale el correo n: el suyo, el del que repite o el de la campaña.
export const subjectOf = (emails, n, kind, subject) => {
  if (!repeats(emails, n, kind)) return subject || '';
  const own = (emails[n - 1].subject || '').trim();
  return own || subjectOf(emails, n - 1, kind, subject);
};

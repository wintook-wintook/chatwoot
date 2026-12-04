// Tareas que se repiten — valores por omisión, lo que se manda al servidor y el texto
// «Cada semana: lunes y jueves · 10:30».

export const UNITS = ['day', 'week', 'month'];
export const WEEKDAYS = [1, 2, 3, 4, 5, 6, 0]; // de lunes a domingo

export const defaultRecurrence = (date = new Date()) => ({
  mode: 'fixed',
  every: 1,
  unit: 'week',
  weekdays: [date.getDay()],
  ends: 'never',
  ends_on: '',
  max_count: 4,
});

// Desde una guardada (para editarla).
export const fromRecurrence = rec => ({
  mode: rec.mode,
  every: rec.every,
  unit: rec.unit,
  weekdays: [...(rec.weekdays || [])],
  ends: (rec.ends_on && 'on') || (rec.max_count && 'after') || 'never',
  ends_on: rec.ends_on || '',
  max_count: rec.max_count || 4,
});

export const recurrencePayload = value => ({
  mode: value.mode,
  every: Math.max(1, Number(value.every) || 1),
  unit: value.unit,
  weekdays:
    value.mode === 'fixed' && value.unit === 'week' ? value.weekdays : [],
  ends_on: value.ends === 'on' ? value.ends_on || null : null,
  max_count: value.ends === 'after' ? Number(value.max_count) || null : null,
  time_zone: Intl.DateTimeFormat().resolvedOptions().timeZone,
});

// Tarea que se repite dentro de un caso (TicketTasks): lo del formulario de la tarea + cada cuánto. Empieza el día
// «Programada para» o, si no hay, hoy.
export const caseRecurrencePayload = (form, recurrence, ticketId, today) => ({
  title: (form.title || '').trim(),
  description: (form.description || '').trim() || undefined,
  priority: form.priority || 'medium',
  estimated_minutes: form.estimated_minutes || null,
  assignee_id: form.assignee_id || undefined,
  case_ticket_id: ticketId,
  starts_on: form.planned_on || today,
  ...recurrencePayload(recurrence),
});

// Al guardar: cuándo sale la primera (2026-12-03, observación de Mario: si la fecha es futura no se crea nada hoy y
// parecía que no se había guardado). `rec`: la que regresa el servidor (generated_count, next_on).
export const firstOutText = (rec, vm) => {
  if (!rec) return '';
  if (Number(rec.generated_count) > 0)
    return vm.$t('RECURRING_TASKS.FIRST_TODAY');
  if (!rec.next_on) return '';
  const date = new Date(`${rec.next_on}T00:00`).toLocaleDateString(
    vm.$i18n?.locale || 'es',
    { weekday: 'long', day: 'numeric', month: 'short' }
  );
  return vm.$t('RECURRING_TASKS.FIRST_ON', { date });
};

// Se repite cada semana: el día sugerido sigue a la fecha (si solo hay uno elegido).
export const weekdayFollowsDate = (recurrence, date) => {
  if (!date || (recurrence.weekdays || []).length > 1) return recurrence;
  return { ...recurrence, weekdays: [new Date(`${date}T00:00`).getDay()] };
};

// El texto corto para la lista y la confirmación. `vm`: el componente (su $t y $tc).
export const describeRecurrence = (rec, vm) => {
  const t = (key, params) => vm.$t(key, params);
  const every = Number(rec.every) || 1;
  const unit = vm.$tc(`RECURRING_TASKS.UNIT_${rec.unit.toUpperCase()}`, every);
  let text;
  if (rec.mode === 'after_done') {
    text = t('RECURRING_TASKS.TEXT_AFTER', { every, unit });
  } else {
    text =
      every === 1
        ? t(`RECURRING_TASKS.TEXT_EVERY_${rec.unit.toUpperCase()}`)
        : t('RECURRING_TASKS.TEXT_EVERY_N', { every, unit });
    const days = WEEKDAYS.filter(d => (rec.weekdays || []).includes(d));
    if (rec.unit === 'week' && days.length) {
      const names = days.map(d => t(`RECURRING_TASKS.DAYS_LONG.${d}`));
      text += `: ${names.join(', ')}`;
    }
  }
  return rec.at_time ? `${text} · ${rec.at_time}` : text;
};

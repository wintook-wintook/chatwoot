// 2026-12-08 — la tarea agendada concluida (realizada o no asistió) ya no sale en el calendario,
// ni su evento de Google (p. ej. el que dejó Calendly).
import CalendarView from '../CalendarView.vue';

const item = (id, status, googleId = null) => ({
  id,
  title: `Tarea ${id}`,
  status,
  start: '2026-12-08T16:00:00Z',
  end: '2026-12-08T17:00:00Z',
  google_event_id: googleId,
  organizer: { id: 1 },
});

const gEvent = id => ({
  id,
  summary: `Evento ${id}`,
  start: { dateTime: '2026-12-08T16:00:00Z' },
  end: { dateTime: '2026-12-08T17:00:00Z' },
});

const shownIds = ({ events = [], agendaItems = [] }) => {
  const added = [];
  const api = { removeAllEvents: vi.fn(), addEvent: e => added.push(e.id) };
  const ctx = {
    ...CalendarView.methods,
    $refs: { fullCalendar: { getApi: () => api } },
    $t: key => key,
    events,
    agendaItems,
    calendars: [],
    availability: [],
    coworkerEvents: [],
    coworkerColors: {},
    schedulableAgentIds: [],
  };
  CalendarView.methods.syncEvents.call(ctx);
  return added;
};

describe('CalendarView — tareas concluidas', () => {
  it('quita el evento de Google ligado a una tarea realizada o no asistió', () => {
    const ids = shownIds({
      events: [gEvent('g1'), gEvent('g2'), gEvent('g3'), gEvent('g4')],
      agendaItems: [
        item(1, 'held', 'g1'),
        item(2, 'no_show', 'g2'),
        item(3, 'scheduled', 'g3'),
      ],
    });
    expect(ids).toEqual(['g3', 'g4']);
  });

  it('quita la tarea concluida que no tiene evento en Google', () => {
    const ids = shownIds({
      agendaItems: [item(1, 'held'), item(2, 'no_show'), item(3, 'scheduled')],
    });
    expect(ids).toEqual(['agenda-3']);
  });
});

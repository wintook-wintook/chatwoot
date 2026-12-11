import AgendaItemsAPI from 'dashboard/api/agendaItems';
import CaseMeetingsAPI from 'dashboard/api/caseMeetings';
import { useAlert } from 'dashboard/composables';
import taskReportFlow from 'dashboard/mixins/taskReportFlow';
import GoogleCalendarView from '../GoogleCalendarView.vue';

// 2026-12-07 — Concluir desde la Agenda (con el reporte de cierre) y editar la de un compañero.
vi.mock('dashboard/api/agendaItems', () => ({
  default: { updateItem: vi.fn(), show: vi.fn() },
}));
vi.mock('dashboard/api/caseMeetings', () => ({ default: { hold: vi.fn() } }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const { methods } = GoogleCalendarView;

const ctxWith = (overrides = {}) => {
  const ctx = {
    ...GoogleCalendarView.data(),
    ...taskReportFlow.data(),
    $t: (key, vars) => (vars ? `${key}:${Object.values(vars).join('|')}` : key),
    $store: { dispatch: vi.fn().mockResolvedValue() },
    ...overrides,
  };
  [methods, taskReportFlow.methods].forEach(group =>
    Object.keys(group).forEach(name => {
      ctx[name] = group[name].bind(ctx);
    })
  );
  ctx.fetchData = vi.fn();
  return ctx;
};

describe('GoogleCalendarView · Concluir', () => {
  beforeEach(() => vi.clearAllMocks());

  it('cierra la ventana del evento y pide el reporte (¿se realizó o no asistió?)', () => {
    const ctx = ctxWith({ showCreateModal: true, editingEvent: { id: 'x' } });
    ctx.concludeItem({ id: 7, title: 'Visita' });
    expect(ctx.showCreateModal).toBe(false);
    expect(ctx.editingEvent).toBe(null);
    expect(ctx.reportItem).toEqual({
      type: 'meeting',
      id: 7,
      title: 'Visita',
      askAttendance: true,
    });
  });

  it('sin caso la concluye por la Agenda; con caso, por el caso', async () => {
    AgendaItemsAPI.updateItem.mockResolvedValue({ data: {} });
    CaseMeetingsAPI.hold.mockResolvedValue({ data: {} });
    const ctx = ctxWith();

    ctx.concludeItem({ id: 7, title: 'Visita' });
    await ctx.onReported({ status: 'no_show' });
    expect(AgendaItemsAPI.updateItem).toHaveBeenCalledWith(7, {
      status: 'no_show',
    });

    ctx.concludeItem({ id: 8, title: 'Junta', case_ticket: { id: 3 } });
    await ctx.onReported({ status: 'held' });
    expect(CaseMeetingsAPI.hold).toHaveBeenCalledWith(3, 8, 'held');
    expect(ctx.fetchData).toHaveBeenCalledTimes(2);
    expect(useAlert).toHaveBeenLastCalledWith(
      'GOOGLE_CALENDAR.EDIT_EVENT.CONCLUDE_DONE'
    );
  });

  it('si el reporte se mandó pero no se pudo concluir, lo dice claro y no lo vuelve a pedir', async () => {
    AgendaItemsAPI.updateItem.mockRejectedValueOnce({
      response: { data: { error: 'Ticket cerrado' } },
    });
    const ctx = ctxWith();
    ctx.concludeItem({ id: 7, title: 'Visita' });
    await ctx.onReported({ status: 'held' });
    expect(useAlert).toHaveBeenCalledWith(
      'GOOGLE_CALENDAR.EDIT_EVENT.CONCLUDE_FAILED:Ticket cerrado'
    );

    AgendaItemsAPI.updateItem.mockResolvedValueOnce({ data: {} });
    ctx.concludeItem({ id: 7, title: 'Visita' });
    expect(ctx.reportItem).toBe(null);
    await Promise.resolve();
    expect(AgendaItemsAPI.updateItem).toHaveBeenCalledTimes(2);
  });

  it('«Editar» del compañero abre la ventana de edición con su tarea completa', async () => {
    const item = {
      id: 9,
      title: 'Demo',
      start: '2026-12-08T16:00:00Z',
      end: '2026-12-08T17:00:00Z',
      can_edit: true,
    };
    AgendaItemsAPI.show.mockResolvedValue({ data: { agenda_item: item } });
    const ctx = ctxWith({
      coworkerEvent: { agendaItem: { id: 9 }, canEditItem: true },
    });
    await ctx.editCoworkerItem();
    expect(AgendaItemsAPI.show).toHaveBeenCalledWith(9);
    expect(ctx.coworkerEvent).toBe(null);
    expect(ctx.showCreateModal).toBe(true);
    expect(ctx.editingEvent).toMatchObject({
      id: 'agenda-9',
      startStr: item.start,
      extendedProps: { agendaItem: item },
    });
  });
});

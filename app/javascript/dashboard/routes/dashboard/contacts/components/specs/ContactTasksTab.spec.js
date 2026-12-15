// «Pendientes» del contacto y de la organización (2026-12-11): por urgencia, Concluir con reporte y Posponer.
import { shallowMount } from '@vue/test-utils';
import ContactTasksTab from '../ContactTasksTab.vue';
import CaseTasksAPI from 'dashboard/api/caseTasks';
import QuickTasksAPI from 'dashboard/api/quickTasks';
import TaskRecurrencesAPI from 'dashboard/api/taskRecurrences';

vi.mock('dashboard/api/caseTasks', () => ({
  default: {
    getMine: vi.fn(),
    clientPending: vi.fn(),
    updateTask: vi.fn(),
    remindClient: vi.fn(),
  },
}));
vi.mock('dashboard/api/quickTasks', () => ({ default: { update: vi.fn() } }));
vi.mock('dashboard/api/taskRecurrences', () => ({
  default: { list: vi.fn() },
}));
// Deja correr las promesas pendientes (las cargas encadenadas).
const flushPromises = async () => {
  for (let i = 0; i < 5; i += 1) {
    // eslint-disable-next-line no-await-in-loop
    await new Promise(resolve => {
      setTimeout(resolve, 0);
    });
  }
};

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const day = n => new Date(Date.now() + n * 86400000).toISOString();
const ROWS = [
  {
    id: 1,
    item_type: 'task',
    title: 'Vencida',
    due_at: day(-2),
    case_ticket: { id: 9, folio: 'C-1', title: 'Caso' },
  },
  {
    id: 2,
    item_type: 'task',
    title: 'Próxima',
    due_at: day(4),
    case_ticket: null,
  },
  {
    id: 3,
    item_type: 'task',
    title: 'Sin fecha',
    due_at: null,
    case_ticket: null,
    report_required: false,
  },
  {
    id: 4,
    item_type: 'task',
    title: 'Del cliente',
    audience: 'client',
    case_ticket: { id: 9, folio: 'C-1', title: 'Caso' },
  },
  {
    id: 5,
    item_type: 'meeting',
    title: 'Visita',
    starts_at: day(1),
    case_ticket: null,
  },
];

const mountTab = (props = { contactId: 3 }) =>
  shallowMount(ContactTasksTab, {
    propsData: props,
    mocks: {
      $t: key => key,
      $tc: key => key,
      $route: { params: { accountId: '1' } },
      $router: { push: vi.fn() },
      $emitter: { on: vi.fn(), off: vi.fn(), emit: vi.fn() },
    },
  });

describe('ContactTasksTab («Pendientes»)', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    CaseTasksAPI.getMine.mockResolvedValue({
      data: { case_tasks: ROWS, meta: { count: ROWS.length } },
    });
    CaseTasksAPI.clientPending.mockResolvedValue({
      data: { pending: { total: 4, overdue: 1 } },
    });
    CaseTasksAPI.updateTask.mockResolvedValue({ data: {} });
    QuickTasksAPI.update.mockResolvedValue({ data: {} });
    TaskRecurrencesAPI.list.mockResolvedValue({
      data: { task_recurrences: [] },
    });
  });

  it('pide lo del contacto (de todos) y acomoda las tareas por urgencia', async () => {
    const wrapper = mountTab();
    await flushPromises();
    expect(CaseTasksAPI.getMine).toHaveBeenCalledWith(
      expect.objectContaining({ contact_id: 3, assignee_id: 'all', page: 1 })
    );
    expect(wrapper.vm.groups.map(g => [g.key, g.rows.map(r => r.id)])).toEqual([
      ['overdue', [1]],
      ['upcoming', [2]],
      ['no_due', [3]],
    ]);
    expect(wrapper.vm.meetings.map(r => r.id)).toEqual([5]);
    expect(wrapper.vm.views.map(v => [v.key, v.count])).toEqual([
      ['tasks', 3],
      ['meetings', 1],
      ['client', 1],
      ['recurring', 0],
    ]);
    expect(wrapper.emitted('summary')[0][0]).toEqual({ total: 4, overdue: 1 });
  });

  it('Concluir pide el reporte de cierre y luego la concluye en su caso', async () => {
    const wrapper = mountTab();
    await flushPromises();
    wrapper.vm.complete(ROWS[0]);
    expect(wrapper.vm.reportItem).toEqual({
      type: 'task',
      id: 1,
      title: 'Vencida',
    });
    await wrapper.vm.onReported({});
    expect(CaseTasksAPI.updateTask).toHaveBeenCalledWith(9, 1, {
      status: 'done',
    });
  });

  it('sin reporte (report_required false) concluye directo; Posponer mueve la fecha de la que no tiene caso', async () => {
    const wrapper = mountTab();
    await flushPromises();
    await wrapper.vm.complete(ROWS[2]);
    expect(QuickTasksAPI.update).toHaveBeenCalledWith(3, { status: 'done' });
    await wrapper.vm.postpone(ROWS[1], 7);
    const [id, data] = QuickTasksAPI.update.mock.calls[1];
    expect(id).toBe(2);
    expect(new Date(data.due_at) > new Date(day(6))).toBe(true);
  });

  it('en la organización: «Contacto:» filtra a esa persona', async () => {
    const wrapper = mountTab({
      organizationId: 7,
      contacts: [
        { id: 1, name: 'Rosa' },
        { id: 2, name: 'Luis' },
      ],
    });
    await flushPromises();
    expect(wrapper.vm.filters).toEqual({
      contact_id: undefined,
      organization_id: 7,
    });
    wrapper.setData({ contactFilter: 2 });
    await flushPromises();
    expect(CaseTasksAPI.getMine).toHaveBeenLastCalledWith(
      expect.objectContaining({ contact_id: 2, organization_id: 7 })
    );
    expect(wrapper.vm.presetContact).toEqual({ id: 2, name: 'Luis' });
  });
});

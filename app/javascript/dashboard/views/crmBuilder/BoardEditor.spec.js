// Constructor › Tableros, paso 2 (2026-12-11): el tablero que se edita, con «Lo principal», secciones y tamaños.
import { shallowMount } from '@vue/test-utils';
import BoardEditor, { draftKey } from './BoardEditor.vue';
import ControlBoardsAPI from 'dashboard/api/controlBoards';

vi.mock('dashboard/api/controlBoards', () => ({
  default: {
    layout: vi.fn(() => Promise.resolve({ data: {} })),
    createBoard: vi.fn(() => Promise.resolve({ data: { id: 5, name: 'X' } })),
    updateBoard: vi.fn(),
    removeIndicator: vi.fn(),
    updateIndicator: vi.fn(),
    suggestGoal: vi.fn(() => Promise.resolve({ data: { value: null } })),
  },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const metrics = [
  { key: 'sales.won', name: 'Ventas', group: 'sales' },
  { key: 'tasks.overdue', name: 'Vencidas', group: 'operation' },
];
const flush = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

const mountEditor = props =>
  shallowMount(BoardEditor, {
    propsData: { metrics, ...props },
    mocks: {
      $t: (x, p) => (p ? `${x} ${JSON.stringify(p)}` : x),
      $route: { params: { accountId: 1 } },
    },
    stubs: { FluentIcon: true, WootButton: true, RouterLink: true },
  });

describe('BoardEditor', () => {
  beforeEach(() => {
    window.localStorage.clear();
    vi.clearAllMocks();
  });

  it('un tablero sin secciones propias arranca con una por área y al acomodarlo las guarda', async () => {
    const board = {
      id: 3,
      name: 'Ventas',
      shared: 'all',
      sections: [],
      indicators: [
        { id: 1, title: 'Ventas', spec: { metric: 'sales.won' }, pinned: true },
        { id: 2, title: 'Vencidas', spec: { metric: 'tasks.overdue' } },
      ],
    };
    const wrapper = mountEditor({ board });
    expect(wrapper.find('[data-test="board-editor-status"]').text()).toBe(
      'CONTROL_BOARD.BUILDER.STATUS_SAVED'
    );
    expect(wrapper.vm.principal.map(i => i.id)).toEqual([1]);
    expect(wrapper.vm.groups.map(g => g.key)).toEqual(['area-operation']);

    wrapper.vm.togglePin(wrapper.vm.principal[0]);
    await flush();
    expect(ControlBoardsAPI.layout).toHaveBeenCalledWith(3, {
      sections: [
        { key: 'area-operation', name: 'CONTROL_BOARD.AREAS.operation' },
        { key: 'area-sales', name: 'CONTROL_BOARD.AREAS.sales' },
      ],
      items: [
        { id: 2, section: 'area-operation', pinned: false, size: 'medium' },
        { id: 1, section: 'area-sales', pinned: false, size: 'medium' },
      ],
    });
  });

  it('el borrador se arma en el navegador y se crea hasta «Guardar tablero», con secciones y tamaños', async () => {
    const draft = {
      name: 'Mi tablero',
      sections: [],
      items: [{ title: 'Ventas', spec: { metric: 'sales.won' } }],
    };
    const wrapper = mountEditor({ draft });
    expect(wrapper.find('[data-test="board-editor-status"]').text()).toBe(
      'CONTROL_BOARD.BUILDER.STATUS_DRAFT'
    );
    wrapper.vm.addItem(
      { title: 'Vencidas', spec: { metric: 'tasks.overdue' } },
      ''
    );
    wrapper.vm.setSize(wrapper.vm.groups[1].items[0], 'large');
    const saved = JSON.parse(window.localStorage.getItem(draftKey(1)));
    expect(saved.items.map(i => [i.title, i.size])).toEqual([
      ['Ventas', 'medium'],
      ['Vencidas', 'large'],
    ]);

    ControlBoardsAPI.createBoard.mockResolvedValue({
      data: { id: 5, name: 'X' },
    });
    await wrapper.vm.saveDraft();
    const payload = ControlBoardsAPI.createBoard.mock.calls[0][0];
    expect(payload.sections.map(s => s.key)).toEqual([
      'area-sales',
      'area-operation',
    ]);
    expect(payload.indicators[1]).toMatchObject({
      title: 'Vencidas',
      section: 'area-operation',
      size: 'large',
      pinned: false,
    });
    expect(wrapper.emitted('saved')[0]).toEqual([5]);
    expect(window.localStorage.getItem(draftKey(1))).toBe(null);
  });

  it('una sección automática que se queda sin tarjetas se quita; la del usuario se queda', async () => {
    const draft = {
      name: 'X',
      sections: [],
      items: [
        { title: 'Ventas', spec: { metric: 'sales.won' } },
        { title: 'Vencidas', spec: { metric: 'tasks.overdue' } },
      ],
    };
    const wrapper = mountEditor({ draft });
    wrapper.vm.newSection = 'Lo de hoy';
    wrapper.vm.addSection();
    const [sales, operation, mine] = wrapper.vm.groups;
    wrapper.vm.moveTo(operation.items[0], sales);
    expect(wrapper.vm.groups.map(g => g.key)).toEqual([sales.key, mine.key]);
  });
});

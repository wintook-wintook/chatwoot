import { shallowMount } from '@vue/test-utils';
import CaseReportsAPI from 'dashboard/api/caseReports';
import CommittedTab, { addValues } from '../CommittedTab.vue';

vi.mock('dashboard/api/caseReports', () => ({
  default: { getPipelineCommitted: vi.fn() },
}));

const item = (id, client, amount) => ({
  id,
  client,
  amount,
  currency: 'MXN',
  folio: `VEN-${id}`,
  title: 'Trato',
  expected_close_at: '2026-12-18',
  days_late: 0,
  moved: 0,
});
const bucket = (key, items, extra = {}) => ({
  key,
  from: '2026-12-16',
  to: '2026-12-20',
  count: items.length,
  values: items.length
    ? [
        {
          currency: 'MXN',
          amount: items.reduce((a, i) => a + i.amount, 0),
          count: items.length,
        },
      ]
    : [],
  items,
  ...extra,
});
const data = {
  total: [{ currency: 'MXN', amount: 600, count: 3 }],
  open_value: [{ currency: 'MXN', amount: 1200, count: 9 }],
  currencies: ['MXN', 'USD'],
  by_type: [],
  buckets: [
    bucket('overdue', [item(1, 'José Núñez', 100)]),
    bucket('this_week', [item(2, 'Acme', 200), item(3, 'Sol', 300)]),
    bucket('rest_of_month', []),
    bucket('later', []),
  ],
};

const mountTab = async () => {
  window.localStorage.clear();
  CaseReportsAPI.getPipelineCommitted.mockResolvedValue({ data });
  const wrapper = shallowMount(CommittedTab, {
    propsData: { baseFilters: { caseTypeId: 4, assigneeId: 7 } },
    mocks: {
      $t: (k, p) => `${k.split('.').slice(4).join('.')}${p?.count ?? ''}`,
      $route: { params: { accountId: 1 }, fullPath: '/x' },
      $router: { push: vi.fn() },
    },
    stubs: { FluentIcon: true },
  });
  await new Promise(resolve => {
    setTimeout(resolve);
  });
  return wrapper;
};

describe('CommittedTab', () => {
  it('pinta las cuatro columnas; el encabezado abre la lista de esas fechas', async () => {
    const wrapper = await mountTab();
    expect(CaseReportsAPI.getPipelineCommitted).toHaveBeenCalledWith(
      expect.objectContaining({ caseTypeId: 4, assigneeId: 7 })
    );
    expect(wrapper.findAll('[data-test^="bucket-"]').length).toBe(4);
    await wrapper
      .find('[data-test="bucket-this_week"] button')
      .trigger('click');
    expect(wrapper.emitted('open')[0][0]).toMatchObject({
      committed: true,
      result: 'open',
      preset: 'custom',
      from: '2026-12-16',
      to: '2026-12-20',
    });
    expect(wrapper.vm.share).toBe('50%');
  });

  it('buscar sin acentos deja lo que coincide y sus totales', async () => {
    const wrapper = await mountTab();
    await wrapper.setData({ search: 'nunez' });
    expect(wrapper.vm.buckets.map(b => b.count)).toEqual([1, 0, 0, 0]);
    expect(wrapper.vm.buckets[0].values).toEqual([
      { currency: 'MXN', amount: 100 },
    ]);
    await wrapper.setData({ search: 'nadie' });
    expect(wrapper.vm.noMatch).toBe(true);
  });

  it('cambia a lista y la recuerda', async () => {
    const wrapper = await mountTab();
    await wrapper.find('[data-test="view-list"]').trigger('click');
    expect(wrapper.find('[data-test="committed-list"]').exists()).toBe(true);
    expect(
      JSON.parse(window.localStorage.getItem('cases.state.1.commercial'))
        .committedTab.view
    ).toBe('list');
  });

  it('nunca suma monedas distintas', () => {
    expect(
      addValues([
        [{ currency: 'MXN', amount: 1 }],
        [
          { currency: 'USD', amount: 5 },
          { currency: 'MXN', amount: 2 },
        ],
      ])
    ).toEqual([
      { currency: 'MXN', amount: 3 },
      { currency: 'USD', amount: 5 },
    ]);
  });
});

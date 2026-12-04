import { shallowMount } from '@vue/test-utils';
import CommittedByType, { totalsByCurrency } from '../CommittedByType.vue';

const row = (name, currency, extra = {}) => ({
  case_type_id: name.length,
  case_type_name: name,
  currency,
  open_count: 2,
  open_amount: 1000,
  committed_count: 1,
  committed_amount: 500,
  overdue: 100,
  this_week: 400,
  rest_of_month: 0,
  later: 0,
  probable: 200,
  committed_percent: 50,
  ...extra,
});

describe('CommittedByType', () => {
  it('suma un total por moneda (nunca pesos con dólares) con su %', () => {
    const totals = totalsByCurrency([
      row('Venta', 'MXN'),
      row('Big', 'MXN', { open_amount: 3000, committed_amount: 1500 }),
      row('Venta', 'USD'),
    ]);
    const mxn = totals.find(t => t.currency === 'MXN');
    expect(mxn).toMatchObject({
      open_count: 4,
      open_amount: 4000,
      committed_amount: 2000,
      committed_percent: 50,
    });
    expect(totals.map(t => t.currency)).toEqual(['MXN', 'USD']);
  });

  it('pinta cada tipo y abre su lista al picarlo', async () => {
    const push = vi.fn();
    const wrapper = shallowMount(CommittedByType, {
      propsData: { rows: [row('Oportunidad Big', 'MXN')] },
      mocks: {
        $t: key => key.split('.').pop(),
        $route: { params: { accountId: 1 } },
        $router: { push },
      },
    });
    expect(wrapper.text()).toContain('Oportunidad Big');
    await wrapper.find('tbody tr').trigger('click');
    expect(push).toHaveBeenCalledWith(
      expect.objectContaining({
        params: { accountId: 1, caseClass: 'commercial' },
      })
    );
  });

  it('sin oportunidades abiertas lo dice', () => {
    const wrapper = shallowMount(CommittedByType, {
      propsData: { rows: [] },
      mocks: { $t: key => key.split('.').pop(), $route: { params: {} } },
    });
    expect(wrapper.text()).toContain('EMPTY');
  });
});

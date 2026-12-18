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

  it('el tipo abre sus comprometidas; la fecha, solo las de esa fecha; el total, las de su moneda', async () => {
    const wrapper = shallowMount(CommittedByType, {
      propsData: { rows: [row('Oportunidad Big', 'MXN')] },
      mocks: { $t: key => key.split('.').pop() },
    });
    expect(wrapper.text()).toContain('Oportunidad Big');
    const rows = wrapper.findAll('tbody tr');
    const last = () => wrapper.emitted('open').pop()[0];
    await rows.at(0).trigger('click');
    expect(last()).toEqual({ caseTypeId: 15, currency: 'MXN' });
    // 3 = Vencido; sin burbujear al renglón
    await rows.at(0).findAll('td').at(3).trigger('click');
    expect(wrapper.emitted('open').length).toBe(1);
    expect(last()).toEqual({
      caseTypeId: 15,
      currency: 'MXN',
      preset: 'overdue',
    });
    await rows.at(1).trigger('click');
    expect(last()).toEqual({ currency: 'MXN' });
  });

  it('las columnas de fecha no se enciman', () => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date(2026, 11, 16, 12)); // miércoles
    const { dates } = CommittedByType.methods;
    expect(dates('this_week')).toEqual({
      preset: 'custom',
      from: '2026-12-16',
      to: '2026-12-20',
    });
    expect(dates('rest_of_month')).toMatchObject({
      from: '2026-12-21',
      to: '2026-12-31',
    });
    expect(dates('later')).toEqual({ preset: 'custom', from: '2027-01-01' });
    vi.useRealTimers();
  });

  it('sin oportunidades abiertas lo dice', () => {
    const wrapper = shallowMount(CommittedByType, {
      propsData: { rows: [] },
      mocks: { $t: key => key.split('.').pop(), $route: { params: {} } },
    });
    expect(wrapper.text()).toContain('EMPTY');
  });
});

// Mi resumen › Reglas de uso: tarjeta propia, vista de equipo y «Corregir».
import { shallowMount } from '@vue/test-utils';

const flushPromises = () =>
  new Promise(r => {
    setTimeout(r);
  });
import UsageRulesAuditAPI from 'dashboard/api/usageRulesAudit';
import UsageRulesAudit from '../UsageRulesAudit.vue';
import { scoreTone, ruleScore } from '../scoreTone';

vi.mock('dashboard/api/usageRulesAudit', () => ({
  default: { show: vi.fn(), items: vi.fn() },
}));

const RULES = [
  { key: 'next_step', area: 'cases' },
  { key: 'overdue_tasks', area: 'agenda', unit: 'days', value: 1 },
  { key: 'stale_opportunities', area: 'sales', pending: true },
];
const BETO = {
  user_id: 2,
  name: 'Beto',
  me: false,
  score: 50,
  rules: {
    next_step: { total: 2, failing: 1 },
    overdue_tasks: { total: 2, failing: 1 },
  },
};
const ANA = {
  user_id: 1,
  name: 'Ana',
  me: true,
  score: 100,
  rules: {
    next_step: { total: 3, failing: 0 },
    overdue_tasks: { total: 0, failing: 0 },
  },
};

const mountIt = async report => {
  UsageRulesAuditAPI.show.mockResolvedValue({ data: report });
  const wrapper = shallowMount(UsageRulesAudit, {
    mocks: {
      $t: (key, v) => (v ? `${key}:${JSON.stringify(v)}` : key),
      $route: { params: { accountId: 1 } },
      $router: { push: vi.fn() },
      $store: {
        getters: { 'teams/getTeams': [], getCurrentRole: 'agent' },
        dispatch: vi.fn(),
      },
    },
    stubs: { 'woot-button': true, 'woot-modal': true, 'router-link': true },
  });
  await flushPromises();
  return wrapper;
};

describe('UsageRulesAudit', () => {
  it('colores y % por regla', () => {
    expect([95, 75, 40, null].map(scoreTone)).toEqual([
      'good',
      'warn',
      'bad',
      'none',
    ]);
    expect(ruleScore({ total: 4, failing: 1 })).toBe(75);
    expect(ruleScore({ total: 0, failing: 0 })).toBeNull();
  });

  it('sin vista de equipo muestra la tarjeta propia', async () => {
    const wrapper = await mountIt({
      rules: RULES,
      team_view: false,
      people: [ANA],
      team: {},
    });
    expect(wrapper.vm.selected.name).toBe('Ana');
    expect(wrapper.find('[data-test="usage-person-detail"]').exists()).toBe(
      true
    );
    expect(wrapper.vm.pendingRules.map(r => r.key)).toEqual([
      'stale_opportunities',
    ]);
  });

  it('el equipo: tarjetas con lo que incumple; al pulsar, su detalle', async () => {
    const wrapper = await mountIt({
      rules: RULES,
      team_view: true,
      people: [BETO, ANA],
      team: {
        next_step: { total: 5, failing: 1, people_failing: 1, score: 80 },
      },
    });
    expect(wrapper.vm.selected).toBeNull();
    expect(wrapper.vm.cards[0].failing.map(f => f.key)).toEqual([
      'next_step',
      'overdue_tasks',
    ]);
    wrapper.vm.onlyFailing = true;
    expect(wrapper.vm.cards.map(c => c.name)).toEqual(['Beto']);
    await wrapper.find('[data-test="usage-card-2"]').trigger('click');
    expect(wrapper.vm.selected.name).toBe('Beto');
  });

  it('«Corregir» pide lo que no cumple de esa persona', async () => {
    UsageRulesAuditAPI.items.mockResolvedValue({
      data: { items: [{ kind: 'case', id: 9, title: 'Venta' }] },
    });
    const wrapper = await mountIt({
      rules: RULES,
      team_view: true,
      people: [BETO],
      team: {},
    });
    await wrapper.vm.fix('next_step', BETO);
    expect(UsageRulesAuditAPI.items).toHaveBeenCalledWith({
      rule: 'next_step',
      user_id: 2,
    });
    expect(wrapper.vm.itemRoute(wrapper.vm.items[0])).toEqual({
      name: 'gestorTickets_detail',
      params: { accountId: 1, id: 9 },
    });
  });
});

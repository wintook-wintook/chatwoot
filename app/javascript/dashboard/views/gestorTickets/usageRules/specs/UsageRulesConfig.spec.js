// Ajustes › Reglas de uso › Reglas a auditar: prender, tolerancia y guardar.
import { shallowMount } from '@vue/test-utils';
import UsageRulesConfig from '../UsageRulesConfig.vue';

const CATALOG = [
  { key: 'next_step', area: 'cases', on: true },
  {
    key: 'overdue_tasks',
    area: 'agenda',
    on: true,
    unit: 'days',
    value: 1,
    min: 0,
    max: 30,
  },
  {
    key: 'stale_opportunities',
    area: 'sales',
    on: false,
    unit: 'days',
    value: 15,
    min: 1,
    max: 180,
  },
];
const RULES = {
  next_step: { on: true, value: null },
  overdue_tasks: { on: true, value: 1 },
  stale_opportunities: { on: false, value: 15 },
};

const mountIt = dispatch =>
  shallowMount(UsageRulesConfig, {
    mocks: {
      $t: key => key,
      $store: {
        getters: {
          'caseTickets/getCaseSettings': {
            usage_rules: RULES,
            usage_rules_catalog: CATALOG,
          },
        },
        dispatch,
      },
      $emitter: { emit: vi.fn() },
    },
    stubs: { 'woot-button': true, 'woot-switch': true },
  });

describe('UsageRulesConfig', () => {
  it('agrupa por área en orden: casos, ventas, agenda', () => {
    const wrapper = mountIt(vi.fn());
    expect(wrapper.vm.groups.map(g => g.area)).toEqual([
      'cases',
      'sales',
      'agenda',
    ]);
    expect(wrapper.vm.isDefault).toBe(true);
    expect(wrapper.vm.dirty).toBe(false);
  });

  it('una tolerancia fuera de rango no deja guardar', () => {
    const wrapper = mountIt(vi.fn());
    wrapper.vm.form.overdue_tasks.value = 99;
    expect(wrapper.vm.invalidKeys).toEqual(['overdue_tasks']);
  });

  it('guarda todas las reglas con su interruptor y tolerancia', async () => {
    const dispatch = vi.fn().mockResolvedValue({});
    const wrapper = mountIt(dispatch);
    wrapper.vm.toggle('stale_opportunities', true);
    wrapper.vm.form.stale_opportunities.value = 20;
    expect(wrapper.vm.dirty).toBe(true);
    await wrapper.vm.save();
    expect(dispatch).toHaveBeenCalledWith('caseTickets/updateSettings', {
      usage_rules: {
        next_step: { on: true },
        overdue_tasks: { on: true, value: 1 },
        stale_opportunities: { on: true, value: 20 },
      },
    });
  });
});

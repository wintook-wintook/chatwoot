import { shallowMount } from '@vue/test-utils';
import SendRulesBox from './SendRulesBox.vue';

// Las reglas de la bandeja (TrackingCampaigns::SendRules) y una campaña que nació con ellas.
const rules = {
  rest_days: 7,
  rest_all_channels: false,
  rest_exempt: ['communicate', 'invite', 'renew'],
  working_hours: true,
  daily_cap: 200,
  warmup: true,
};
const form = (changes = {}, brief = {}) => ({
  respect_working_hours: true,
  daily_cap: 200,
  ...changes,
  brief: { rest_days: 7, rest_all_channels: false, warmup: true, ...brief },
});
const mount = (f, props = {}) =>
  shallowMount(SendRulesBox, {
    propsData: {
      form: f,
      rules,
      inboxName: 'Marketing',
      kind: 'offer',
      isEmail: true,
      ...props,
    },
    mocks: {
      $t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
    },
  });
const last = w => w.emitted('update:form').pop()[0];

describe('SendRulesBox', () => {
  it('igual que la bandeja: dice de dónde vienen y nada marcado «solo esta campaña»', () => {
    const w = mount(form());
    expect(w.find('[data-test=send-rules-from]').text()).toContain('Marketing');
    expect(w.text()).not.toContain('SEND_RULES.OWN');
    expect(w.find('[data-test=send-rules-changed]').exists()).toBe(false);
  });

  it('un tipo sin descanso en la bandeja (Invitar): 0 días es lo de la bandeja', () => {
    const w = mount(form({}, { rest_days: 0 }), { kind: 'invite' });
    expect(w.find('[data-test=reset-rest]').exists()).toBe(false);
  });

  it('lo que cambió solo aquí se marca y se regresa al de la bandeja', async () => {
    const w = mount(form({ daily_cap: 50 }, { rest_days: 3 }));
    expect(w.find('[data-test=send-rules-changed]').text()).toContain('"n":2');

    await w.find('[data-test=reset-cap]').trigger('click');
    expect(last(w).daily_cap).toBe(200);

    await w.find('[data-test=reset-all]').trigger('click');
    expect(last(w)).toMatchObject({
      respect_working_hours: true,
      daily_cap: 200,
      brief: { rest_days: 7, rest_all_channels: false, warmup: true },
    });
  });

  it('cambiar un campo lo deja solo para esta campaña', async () => {
    const w = mount(form());
    const days = w.find('[data-test=rest-days]');
    days.element.value = '0';
    await days.trigger('change');
    expect(last(w).brief.rest_days).toBe(0);

    await w.find('[data-test=working-hours]').setChecked(false);
    expect(last(w).respect_working_hours).toBe(false);
  });

  it('modo rápido: el resumen y la casilla del horario, sin los demás campos', () => {
    const w = mount(form(), { quick: true });
    expect(w.find('[data-test=send-rules]').exists()).toBe(true);
    expect(w.find('[data-test=working-hours]').exists()).toBe(true);
    expect(w.find('[data-test=rest-days]').exists()).toBe(false);
  });

  it('sin bandeja: sin comparar', () => {
    const w = mount(form({ daily_cap: 10 }), { rules: null });
    expect(w.find('[data-test=send-rules-from]').text()).toContain('OWN_ONLY');
    expect(w.find('[data-test=send-rules-changed]').exists()).toBe(false);
  });
});

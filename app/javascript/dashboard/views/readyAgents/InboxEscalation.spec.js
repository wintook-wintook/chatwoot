import { shallowMount } from '@vue/test-utils';
import InboxEscalation from './InboxEscalation.vue';

const inboxes = [
  {
    id: 1,
    name: 'WhatsApp Ventas',
    auto_assignment_config: {
      escalation: { enabled: true, level1_minutes: 15, level2_minutes: 45 },
    },
  },
  { id: 2, name: 'Correo Soporte', auto_assignment_config: {} },
];

const mount = inboxIds =>
  shallowMount(InboxEscalation, {
    propsData: { inboxIds },
    mocks: {
      $t: (key, params) => `${key}${params ? JSON.stringify(params) : ''}`,
      $store: { getters: { 'inboxes/getInboxes': inboxes } },
    },
  });

describe('InboxEscalation', () => {
  it('dice por bandeja si tiene escalamiento (con sus tiempos) o no; no se cambia aquí', () => {
    const w = mount([1, 2]);
    expect(w.find('[data-test=escalation-on]').text()).toContain('"one":15');
    expect(w.find('[data-test=escalation-off]').text()).toContain(
      'Correo Soporte'
    );
    expect(w.find('select').exists()).toBe(false);
  });

  it('sin bandeja todavía, lo dice', () => {
    expect(mount([]).text()).toContain('ESCALATION_NO_INBOX');
  });
});

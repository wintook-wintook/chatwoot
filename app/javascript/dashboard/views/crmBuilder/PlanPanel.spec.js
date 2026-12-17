// Plan-Constructor-CRM — las piezas de catálogo y el ejemplo en «Así va quedando tu Kontrolya» (2026-12-09).
import { shallowMount } from '@vue/test-utils';
import PlanPanel from './PlanPanel.vue';

const mountPanel = plan =>
  shallowMount(PlanPanel, {
    propsData: {
      state: {
        plan,
        changes: [{ area: 'extras', piece: 'products', name: 'Corte' }],
        presets: {
          obligation_types: { isr_iva: 'Declaración mensual ISR e IVA' },
        },
      },
    },
    mocks: {
      $t: (x, p) => (p ? `${x} ${JSON.stringify(p)}` : x),
      $route: { params: { accountId: 1 } },
    },
    stubs: { FluentIcon: true, WootButton: true },
  });

describe('PlanPanel', () => {
  it('pinta productos (nuevo, con precio y duración), obligaciones con su nombre y el ejemplo', () => {
    const wrapper = mountPanel({
      products: [{ name: 'Corte', kind: 'service', price: 250, minutes: 45 }],
      obligation_types: ['isr_iva'],
      examples: true,
    });
    const products = wrapper.find('[data-test="plan-products"]').text();
    expect(products).toContain('Corte');
    expect(products).toContain('CRM_BUILDER.NEW');
    expect(products).toContain('$250 · 45 min');
    expect(
      wrapper.find('[data-test="plan-obligation_types"]').text()
    ).toContain('Declaración mensual ISR e IVA');
    expect(wrapper.find('[data-test="plan-examples"]').exists()).toBe(true);
    expect(wrapper.vm.isEmpty).toBe(false);
  });

  it('avisa que falta elegir qué equipos recibe el taller que se va a activar', async () => {
    const wrapper = mountPanel({ modules: { workshop: true } });
    const find = () => wrapper.find('[data-test="workshop-needs-types"]');
    expect(find().exists()).toBe(false);
    const state = {
      ...wrapper.props('state'),
      changes: [{ area: 'workshop_setup', label: 'Activar el taller' }],
    };
    await wrapper.setProps({ state });
    expect(find().exists()).toBe(true);
    await wrapper.setProps({
      state: { ...state, plan: { equipment_types: ['vehicle'] } },
    });
    expect(find().exists()).toBe(false);
  });

  it('quitar el ejemplo o una pieza manda el plano sin eso', () => {
    const wrapper = mountPanel({
      labels: ['vip', 'mayoreo'],
      examples: true,
    });
    wrapper.vm.dropExamples();
    wrapper.vm.remove('labels', 0);
    const [first, second] = wrapper.emitted('save').map(e => e[0]);
    expect(first.examples).toBe(false);
    expect(second.labels).toEqual(['mayoreo']);
  });
});

import { mount, createLocalVue } from '@vue/test-utils';
import ChatTypeTabs from './ChatTypeTabs.vue';

// Como woot-tabs: cada pestaña avisa su posición al hacer clic.
const localVue = createLocalVue();
localVue.component('woot-tabs', {
  render(h) {
    return h('ul', this.$slots.default);
  },
});
localVue.component('woot-tabs-item', {
  props: { name: { type: String, default: '' } },
  methods: {
    click() {
      this.$parent.$emit('change', this.$parent.$children.indexOf(this));
    },
  },
  render(h) {
    return h('li', { class: 'tabs-title' }, [
      h('a', { on: { click: this.click } }, this.name),
    ]);
  },
});
localVue.directive('on-clickaway', {});

// 2026-12-18: «No asignadas ▾» con su menú (Sin asignar / En campaña).
const items = [
  { key: 'me', name: 'Mías', count: 1 },
  {
    key: 'unassigned',
    name: 'No asignadas',
    count: 2,
    options: [
      { key: 'unassigned', name: 'Sin asignar', count: 2 },
      { key: 'campaign', name: 'En campaña', count: 9 },
    ],
  },
  { key: 'all', name: 'Todas', count: 3 },
];

describe('ChatTypeTabs con menú', () => {
  it('la pestaña con opciones abre su menú y cambia a la vista elegida', async () => {
    const wrapper = mount(ChatTypeTabs, {
      localVue,
      propsData: { items, activeTab: 'me' },
    });
    expect(wrapper.text()).toContain('No asignadas ▾');
    await wrapper.findAll('.tabs-title a').at(1).trigger('click');
    expect(wrapper.emitted('chatTabChange')[0]).toEqual(['unassigned']);
    const menu = wrapper.find('[data-test=chat-tab-menu]');
    expect(menu.text()).toContain('En campaña');

    await wrapper.find('[data-test=chat-tab-option-campaign]').trigger('click');
    expect(wrapper.emitted('chatTabChange')[1]).toEqual(['campaign']);
    expect(wrapper.find('[data-test=chat-tab-menu]').exists()).toBe(false);
  });

  it('sin opciones, como siempre', async () => {
    const wrapper = mount(ChatTypeTabs, {
      localVue,
      propsData: { items: [items[0], items[2]], activeTab: 'me' },
    });
    await wrapper.findAll('.tabs-title a').at(1).trigger('click');
    expect(wrapper.emitted('chatTabChange')[0]).toEqual(['all']);
    expect(wrapper.find('[data-test=chat-tab-menu]').exists()).toBe(false);
  });
});

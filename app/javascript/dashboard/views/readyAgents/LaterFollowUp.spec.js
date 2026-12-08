import { shallowMount } from '@vue/test-utils';
import LaterFollowUp from './LaterFollowUp.vue';

// 2026-12-08: después de 24 h, hasta 3 seguimientos y por canal.
const mountLater = props =>
  shallowMount(LaterFollowUp, {
    propsData: {
      value: { nudges: 2, templates: [], template_days: 2, later: 2 },
      ...props,
    },
    mocks: {
      $t: key => key,
      $route: { params: { accountId: 1 } },
      $router: { resolve: () => ({ href: '/plantillas/nueva' }) },
    },
  });

describe('LaterFollowUp', () => {
  it('en el chat de la página le escribe con sus palabras; en Facebook avisa que ahí termina', () => {
    const wrapper = mountLater({
      inboxes: [
        { id: 1, name: 'Chat web', channel_type: 'Channel::WebWidget' },
        { id: 2, name: 'Facebook', channel_type: 'Channel::FacebookPage' },
      ],
    });
    expect(wrapper.find('[data-test="free-channels"]').exists()).toBe(true);
    expect(wrapper.find('[data-test="meta-channels"]').exists()).toBe(true);
  });

  it('WhatsApp sin plantillas: liga para crearla con Dali', () => {
    const wrapper = mountLater({
      inboxes: [{ id: 3, name: 'WhatsApp', channel_type: 'Channel::Whatsapp' }],
    });
    expect(
      wrapper.find('[data-test="no-templates"] a').attributes('href')
    ).toBe('/plantillas/nueva');
  });

  it('WhatsApp: una plantilla por seguimiento y al bajar la cuenta se quitan las de más', async () => {
    const wrapper = mountLater({
      inboxes: [{ id: 3, name: 'WhatsApp', channel_type: 'Channel::Whatsapp' }],
      templates: ['oferta', 'toque_seguimiento'],
      value: { templates: ['toque_seguimiento', 'oferta'], later: 2 },
    });
    expect(wrapper.vm.sortedTemplates[0]).toBe('toque_seguimiento');
    wrapper.vm.setLater(1);
    expect(wrapper.emitted().input[0][0]).toMatchObject({
      later: 1,
      templates: ['toque_seguimiento'],
    });
  });
});

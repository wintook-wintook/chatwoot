import { shallowMount } from '@vue/test-utils';
import AiVoiceAPI from 'dashboard/api/aiVoice';
import CompanyVoice from './CompanyVoice.vue';

// 2026-12-09: «Formato de los mensajes» junto al tono.
vi.mock('dashboard/api/aiVoice', () => ({
  default: { get: vi.fn(), update: vi.fn(), formatSuggest: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const flushPromises = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

const mountVoice = async () => {
  AiVoiceAPI.get.mockResolvedValue({
    data: {
      voice: { tone: 'formal' },
      business: {},
      format: { emojis: 'none' },
    },
  });
  const wrapper = shallowMount(CompanyVoice, {
    propsData: { embedded: true },
    mocks: { $t: key => key, $route: { query: {} } },
    stubs: {
      'woot-button': {
        template: '<button @click="$emit(\'click\', $event)"><slot /></button>',
      },
    },
  });
  await flushPromises();
  return wrapper;
};

describe('CompanyVoice · formato', () => {
  it('carga el formato guardado con lo de omisión en lo demás', async () => {
    const wrapper = await mountVoice();
    expect(wrapper.find('[data-test="format-emojis"]').element.value).toBe(
      'none'
    );
    expect(wrapper.find('[data-test="format-signature"]').element.value).toBe(
      'first'
    );
  });

  it('«Armarlo con Dali» acomoda los combos y enseña las sugerencias', async () => {
    const wrapper = await mountVoice();
    AiVoiceAPI.formatSuggest.mockResolvedValue({
      data: {
        format: { spacing: 'compact', notes: 'Con su nombre' },
        tips: ['Bienvenida de «Ana»: sobra un ¿'],
      },
    });
    await wrapper.find('[data-test="format-suggest"]').trigger('click');
    await flushPromises();
    expect(wrapper.find('[data-test="format-spacing"]').element.value).toBe(
      'compact'
    );
    expect(wrapper.find('[data-test="format-tips"]').text()).toContain(
      'sobra un ¿'
    );
  });

  it('guardar manda el formato', async () => {
    const wrapper = await mountVoice();
    AiVoiceAPI.update.mockResolvedValue({ data: { voice: {}, format: {} } });
    await wrapper.find('form').trigger('submit');
    expect(AiVoiceAPI.update.mock.calls[0][2]).toMatchObject({
      emojis: 'none',
    });
  });
});

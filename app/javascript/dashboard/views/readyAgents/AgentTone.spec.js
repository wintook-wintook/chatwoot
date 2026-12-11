import { shallowMount } from '@vue/test-utils';
import AiVoiceAPI from 'dashboard/api/aiVoice';
import AgentTone from './AgentTone.vue';

const flushPromises = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

// 2026-12-09: el tono del agente parte del de «Cómo habla tu empresa».
vi.mock('dashboard/api/aiVoice', () => ({ default: { get: vi.fn() } }));

const mountTone = value =>
  shallowMount(AgentTone, {
    propsData: { value },
    mocks: { $t: (key, params) => (params ? `${key}|${params.tone}` : key) },
  });

describe('AgentTone', () => {
  it('por omisión «Igual que la empresa» con el tono de la empresa', async () => {
    AiVoiceAPI.get.mockResolvedValue({ data: { voice: { tone: 'formal' } } });
    const wrapper = mountTone('');
    await flushPromises();
    const select = wrapper.find('[data-test="agent-tone"]');
    expect(select.element.value).toBe('empresa');
    expect(wrapper.findAll('option').at(0).text()).toBe(
      'READY_AGENTS.AGENT_TONE.SAME_AS_COMPANY|READY_AGENTS.TONES.formal'
    );
  });

  it('sin tono en la empresa dice cercano; elegir otro lo manda', async () => {
    AiVoiceAPI.get.mockResolvedValue({ data: { voice: {} } });
    const wrapper = mountTone('empresa');
    await flushPromises();
    expect(wrapper.findAll('option').at(0).text()).toContain(
      'READY_AGENTS.TONES.cercano'
    );
    await wrapper.find('[data-test="agent-tone"]').setValue('directo');
    expect(wrapper.emitted('input')[0]).toEqual(['directo']);
  });
});

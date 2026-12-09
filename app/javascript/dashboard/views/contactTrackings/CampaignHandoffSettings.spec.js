import { shallowMount } from '@vue/test-utils';
import CampaignHandoffSettings from './CampaignHandoffSettings.vue';

// 2026-12-09: con escalamiento en la bandeja de la campaña, ese manda y no se piden horas.
vi.mock('dashboard/api/kanbanTypeProcesses', () => ({
  default: { get: vi.fn().mockResolvedValue({ data: [] }) },
}));
vi.mock('dashboard/api/trackingCampaigns', () => ({ default: {} }));

const mountSettings = escalation =>
  shallowMount(CampaignHandoffSettings, {
    propsData: { campaign: { id: 1, inbox_id: 7 } },
    mocks: {
      $t: (key, params) => (params ? `${key}|${JSON.stringify(params)}` : key),
      $store: {
        getters: {
          'inboxes/getInbox': () => ({
            name: 'WhatsApp',
            auto_assignment_config: { escalation },
          }),
        },
      },
    },
    stubs: { 'woot-modal-header': true },
  });

describe('CampaignHandoffSettings', () => {
  it('bandeja con escalamiento: aviso en lugar de las horas', () => {
    const wrapper = mountSettings({
      enabled: true,
      level1_minutes: 10,
      level2_minutes: 30,
    });
    expect(wrapper.find('[data-test="handoff-by-inbox"]').text()).toContain(
      '"one":10'
    );
    expect(wrapper.find('input[type="number"]').exists()).toBe(false);
  });

  it('sin escalamiento: las horas de siempre', () => {
    const wrapper = mountSettings({ enabled: false });
    expect(wrapper.find('[data-test="handoff-by-inbox"]').exists()).toBe(false);
    expect(wrapper.findAll('input[type="number"]').length).toBe(2);
  });
});

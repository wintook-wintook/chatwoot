import { shallowMount } from '@vue/test-utils';
import CampaignRulesPage from './CampaignRulesPage.vue';
import CampaignRulesAPI from 'dashboard/api/campaignRules';

vi.mock('dashboard/api/campaignRules', () => ({
  default: { show: vi.fn(), update: vi.fn() },
}));
vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: true }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const rules = {
  rest_days: 7,
  rest_all_channels: false,
  rest_exempt: ['communicate', 'invite', 'renew'],
  working_hours: true,
  daily_cap: null,
  warmup: false,
};
const flush = () =>
  new Promise(r => {
    setTimeout(r, 0);
  });

describe('CampaignRulesPage', () => {
  it('enseña cada regla con lo recomendado del canal y guarda los tipos sin descanso', async () => {
    CampaignRulesAPI.show.mockResolvedValue({
      data: { rules, kinds: ['offer', 'communicate'], email: false },
    });
    CampaignRulesAPI.update.mockResolvedValue({ data: { rules } });
    const w = shallowMount(CampaignRulesPage, {
      propsData: { inbox: { id: 3 } },
      mocks: { $t: key => key },
      stubs: { SettingsSection: { template: '<div><slot /></div>' } },
    });
    await flush();
    expect(w.find('[data-test=rules-rest-tip]').text()).toBe(
      'INBOX_MGMT.CAMPAIGN_RULES.TIPS.WHATSAPP.REST'
    );
    expect(w.find('[data-test=rules-warmup]').exists()).toBe(false);
    await w.find('[data-test=rules-exempt-communicate]').setChecked(false);
    await w.find('[data-test=rules-save]').trigger('click');
    expect(CampaignRulesAPI.update).toHaveBeenCalledWith(
      3,
      expect.objectContaining({ rest_exempt: ['invite', 'renew'] })
    );
  });
});

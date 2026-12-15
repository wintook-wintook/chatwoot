import { shallowMount } from '@vue/test-utils';
import CampaignTalk from './CampaignTalk.vue';

const notes = (kind, instructions = '') =>
  shallowMount(CampaignTalk, {
    propsData: { brief: { kind }, attend: { settings: { instructions } } },
    mocks: { $t: key => key },
  }).vm.showNotes;

describe('CampaignTalk › Indicaciones', () => {
  it('Invitar no las enseña, salvo que ya estén escritas', () => {
    expect(notes('invite')).toBe(false);
    expect(notes('invite', 'No prometas lugares')).toBe(true);
  });

  it('los demás siguen igual; Comunicar no las lleva', () => {
    ['offer', 'reactivate', 'renew', 'survey'].forEach(kind =>
      expect(notes(kind)).toBe(true)
    );
    expect(notes('communicate')).toBe(false);
  });
});

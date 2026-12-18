import getters, { isInCampaign } from '../../conversations/getters';
import { allowedAssigneeTabs } from 'dashboard/helper/accessHelper';

// «En campaña» (2026-12-18)
const campaignChat = {
  id: 1,
  status: 'open',
  meta: { assignee: null },
  additional_attributes: { ai_campaign: 7 },
};
const unassignedChat = { id: 2, status: 'open', meta: { assignee: null } };
const takenChat = {
  id: 3,
  status: 'open',
  meta: { assignee: { id: 9 } },
  additional_attributes: { ai_campaign: 7 },
};
const state = { allConversations: [campaignChat, unassignedChat, takenChat] };
const filters = { status: 'open' };
const ids = list => list.map(c => c.id);

describe('pestaña «En campaña»', () => {
  it('sin responsable y con la marca de la campaña', () => {
    expect(isInCampaign(campaignChat)).toBe(true);
    expect(isInCampaign(unassignedChat)).toBe(false);
    expect(isInCampaign(takenChat)).toBe(false);
  });

  it('no se mezclan con «No asignadas» ni «Todas»', () => {
    expect(ids(getters.getCampaignChats(state)(filters))).toEqual([1]);
    expect(ids(getters.getUnAssignedChats(state)(filters))).toEqual([2]);
    expect(ids(getters.getAllStatusChats(state)(filters))).toEqual([2, 3]);
  });

  it('solo la ven el Administrador y el Supervisor', () => {
    const tabs = ['me', 'unassigned', 'campaign', 'all'];
    const areas = { conversations: 'all' };
    const tabsOf = role =>
      allowedAssigneeTabs({ role, areas }, 'conversations', tabs);
    expect(tabsOf('administrator')).toContain('campaign');
    expect(tabsOf('supervisor')).toContain('campaign');
    expect(tabsOf('seller')).not.toContain('campaign');
  });
});

import types from '../../../mutation-types';
import { mutations } from '../../conversationStats';

describe('#mutations', () => {
  describe('#SET_CONV_TAB_META', () => {
    it('set conversation stats correctly', () => {
      const state = {};
      mutations[types.SET_CONV_TAB_META](state, {
        mine_count: 1,
        unassigned_count: 1,
        all_count: 2,
        campaign_count: 3,
      });
      expect(state).toEqual({
        aiAgents: {},
        campaignCount: 3,
        mineCount: 1,
        unAssignedCount: 1,
        allCount: 2,
      });
    });
  });
});

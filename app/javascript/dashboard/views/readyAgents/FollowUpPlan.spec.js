import { shallowMount } from '@vue/test-utils';
import FollowUpPlan from './FollowUpPlan.vue';

// 2026-12-08: con «Atención a prospectos», las plantillas para retomar la plática van primero y las demás aparte.
const mountPlan = props =>
  shallowMount(FollowUpPlan, {
    propsData: {
      value: { nudges: 2, templates: [], template_days: 2 },
      templates: [
        'toque_seguimiento',
        'recordatorio_evento',
        'vencimiento_contrato',
        'toque_ultimo',
      ],
      ...props,
    },
    mocks: { $t: key => key },
  });

describe('FollowUpPlan', () => {
  it('prospectos: primero las de seguimiento; eventos y contratos aparte', () => {
    const { vm } = mountPlan();
    expect(vm.shownTemplates).toEqual(['toque_seguimiento', 'toque_ultimo']);
    expect(vm.otherTemplates).toEqual([
      'recordatorio_evento',
      'vencimiento_contrato',
    ]);
  });

  it('los demás agentes ven todas como antes', () => {
    const { vm } = mountPlan({ kind: 'campaign_seller' });
    expect(vm.shownTemplates).toHaveLength(4);
    expect(vm.otherTemplates).toEqual([]);
  });
});

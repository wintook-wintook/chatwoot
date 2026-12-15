import { shallowMount } from '@vue/test-utils';
import AppointmentsPitch from './AppointmentsPitch.vue';
import { stepsOf, KINDS, GUIDE_KEYS } from './wizardSteps';
import { CAMPAIGN_KINDS } from './CampaignKindPicker.vue';

const mount = brief =>
  shallowMount(AppointmentsPitch, {
    propsData: { brief: { kind: 'appointments', facts: {}, ...brief } },
    mocks: { $t: key => key },
  });

describe('Generar citas', () => {
  it('es un tipo de campaña con «Cuando le interesa»', () => {
    expect(KINDS).toContain('appointments');
    expect(CAMPAIGN_KINDS).toContain('appointments');
    // Reactivar ya no se elige aparte: es Vender productos a «Clientes que ya no compran».
    expect(CAMPAIGN_KINDS).not.toContain('reactivate');
    expect(CAMPAIGN_KINDS[0]).toBe('communicate');
    expect(GUIDE_KEYS.appointments).toBe('APPT_FLOW');
    expect(stepsOf('appointments')).toContain('interest');
  });

  it('qué haces, el gancho y su vigencia van al brief', async () => {
    const w = mount({ facts: { more: 'x' } });
    await w
      .find('[data-test=appointments-what]')
      .setValue('Aire acondicionado');
    expect(w.emitted('update:brief')[0][0].offer_what).toBe(
      'Aire acondicionado'
    );
    await w
      .find('[data-test=appointments-hook]')
      .setValue('Diagnóstico gratis');
    expect(w.emitted('update:brief')[1][0].facts).toEqual({
      more: 'x',
      hook: 'Diagnóstico gratis',
    });
    await w.find('[data-test=appointments-valid]').setValue('2026-12-31');
    expect(w.emitted('update:brief')[2][0].valid_until).toBe('2026-12-31');
  });
});

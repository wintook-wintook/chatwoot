// 2026-12-01 — «Configuración de cuenta» dentro de Tu empresa: Datos, Marca y Asistente son pestañas que muestran
// su parte de account/Index.vue; abre en «Datos».
import { shallowMount } from '@vue/test-utils';
import BusinessProfile from './BusinessProfile.vue';

const mountProfile = section =>
  shallowMount(BusinessProfile, {
    methods: { load: vi.fn() },
    mocks: {
      $t: key => key,
      $route: { query: section ? { section } : {} },
      $router: { replace: vi.fn(() => Promise.resolve()) },
    },
  });

describe('BusinessProfile — pestañas', () => {
  it('abre en General, con todas las pestañas y el Asistente al final', () => {
    const wrapper = mountProfile();
    expect(wrapper.vm.sections.map(s => s.key)).toEqual([
      'general',
      'modulos',
      'voz',
      'interno',
      'asistente',
    ]);
    expect(wrapper.vm.accountPart).toBe('general');
  });

  it('General junta Cuenta y Logo y colores; las ligas viejas (Datos, Marca, Capacidades) abren General', () => {
    expect(mountProfile('datos').vm.section).toBe('general');
    expect(mountProfile('marca').vm.section).toBe('general');
    expect(mountProfile('capacidades').vm.section).toBe('general');
    expect(mountProfile('asistente').vm.accountPart).toBe('assistant');
    expect(mountProfile('modulos').vm.accountPart).toBe('');
  });
});

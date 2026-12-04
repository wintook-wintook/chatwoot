// Plan-Organizaciones O1 — el formulario llena desde el contacto y Público en general no factura.
import { shallowMount } from '@vue/test-utils';
import OrganizationForm from '../OrganizationForm.vue';

const mountForm = props =>
  shallowMount(OrganizationForm, {
    propsData: { show: true, ...props },
    mocks: {
      $t: x => x,
      $store: {
        getters: {
          'agents/getAgents': [],
          'accounts/hasCapability': () => true,
        },
        dispatch: vi.fn(),
      },
    },
    stubs: { WootModal: true, WootModalHeader: true, WootSubmitButton: true },
  });

describe('OrganizationForm', () => {
  it('el campo «Empresa» del contacto ya no se usa: propone Público en general con su nombre', () => {
    const wrapper = mountForm({
      contact: {
        id: 1,
        name: 'Luis',
        email: 'luis@acme.mx',
        additional_attributes: { company_name: 'Acme SA' },
      },
    });
    expect(wrapper.vm.form).toMatchObject({
      name: 'Luis',
      kind: 'general_public',
    });
  });

  it('sin empresa escrita propone Público en general con su nombre', () => {
    const wrapper = mountForm({
      contact: { id: 2, name: 'Ana López', phone_number: '+5255' },
    });
    expect(wrapper.vm.form).toMatchObject({
      name: 'Ana López',
      kind: 'general_public',
      phone_number: '+5255',
    });
  });

  it('Público en general no manda RFC ni datos de empresa', () => {
    const wrapper = mountForm();
    Object.assign(wrapper.vm.form, {
      name: 'Ana',
      kind: 'general_public',
      tax_id: 'XAXX010101000',
      legal_name: 'Ana SA',
      cfdi_use: 'G03',
    });
    expect(wrapper.vm.payload()).toMatchObject({
      kind: 'general_public',
      tax_id: null,
      legal_name: null,
      cfdi_use: null,
    });
  });

  it('una empresa manda lo de CRM Zeus: listas, crédito, estatus y suspensión', () => {
    const wrapper = mountForm();
    Object.assign(wrapper.vm.form, {
      name: 'Acme',
      kind: 'company',
      legal_name: 'Acme SA de CV',
      zone_id: 7,
      industry_id: '',
      credit_limit: '1500',
      status: 'delinquent',
      suspension_reason: 'Debe',
    });
    expect(wrapper.vm.payload()).toMatchObject({
      legal_name: 'Acme SA de CV',
      zone_id: 7,
      industry_id: null,
      credit_limit: 1500,
      status: 'delinquent',
      suspension_reason: 'Debe',
    });
    wrapper.vm.form.status = 'active';
    expect(wrapper.vm.payload().suspension_reason).toBeNull();
  });
});

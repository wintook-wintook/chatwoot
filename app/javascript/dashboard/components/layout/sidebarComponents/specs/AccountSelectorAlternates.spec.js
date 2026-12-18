import AccountSelector from '../AccountSelector.vue';
import { createLocalVue, mount } from '@vue/test-utils';
import Vuex from 'vuex';
import VueI18n from 'vue-i18n';
import i18n from 'dashboard/i18n';
import WootModal from 'dashboard/components/Modal.vue';
import WootModalHeader from 'dashboard/components/ModalHeader.vue';
import FluentIcon from 'shared/components/FluentIcon/DashboardIcon.vue';
import AlternateAccountsAPI from 'dashboard/api/alternateAccounts';

vi.mock('dashboard/api/alternateAccounts', () => ({
  default: {
    listFor: vi.fn(),
    enter: vi.fn(),
    entryStatus: vi.fn(),
  },
}));

const localVue = createLocalVue();
localVue.component('woot-modal', WootModal);
localVue.component('woot-modal-header', WootModalHeader);
localVue.component('fluent-icon', FluentIcon);
localVue.use(Vuex);
localVue.use(VueI18n);

const i18nConfig = new VueI18n({ locale: 'es', messages: i18n });

const mountWith = (role, listData) => {
  AlternateAccountsAPI.listFor.mockResolvedValue({ data: listData });
  const currentUser = {
    id: 5,
    accounts: [
      { id: 1, name: 'Principal', role },
      { id: 20, name: 'Demo', role: 'agent', parent_account_id: 1 },
    ],
  };
  const store = new Vuex.Store({
    modules: {
      auth: {
        getters: {
          getCurrentAccountId: () => 1,
          getCurrentUser: () => currentUser,
        },
      },
    },
  });
  return mount(AccountSelector, {
    store,
    localVue,
    i18n: i18nConfig,
    propsData: { showAccountModal: true },
    stubs: {
      WootButton: { template: '<button><slot /></button>' },
      AlternateRolePicker: true,
      AlternateAccountForm: true,
    },
  });
};

const flush = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

describe('selector con cuentas alternas', () => {
  it('el Administrador ve la marca, «Administrar» y «+ Cuenta alterna»', async () => {
    const wrapper = mountWith('administrator', {
      can_manage: true,
      confirmed: true,
      users: [],
      alternate_accounts: [
        { id: 20, name: 'Demo', contacts: 3, contact_limit: 50, user_ids: [] },
        { id: 21, name: 'Sin mí', contacts: 0, contact_limit: 50 },
      ],
    });
    await flush();
    expect(wrapper.find('[data-test="account-row-20"]').text()).toContain(
      'Alterna'
    );
    expect(wrapper.find('[data-test="account-row-20"]').text()).toContain(
      '3 de 50 contactos'
    );
    expect(wrapper.find('[data-test="account-row-21"]').text()).toContain(
      'No estás en la lista'
    );
    expect(wrapper.find('[data-test="alternate-manage-20"]').exists()).toBe(
      true
    );
    expect(wrapper.find('[data-test="alternate-add"]').exists()).toBe(true);
  });

  it('quien no es Administrador no crea alternas y al entrar escoge su rol', async () => {
    const wrapper = mountWith('agent', {
      can_manage: false,
      alternate_accounts: [{ id: 20, name: 'Demo' }],
    });
    await flush();
    expect(wrapper.find('[data-test="alternate-add"]').exists()).toBe(false);
    await wrapper.find('[data-test="account-row-20"]').trigger('click');
    expect(wrapper.vm.picking.id).toBe(20);
    expect(AlternateAccountsAPI.enter).not.toHaveBeenCalled();
  });

  it('sin confirmar su correo, el botón no se puede usar', async () => {
    const wrapper = mountWith('administrator', {
      can_manage: true,
      confirmed: false,
      alternate_accounts: [],
    });
    await flush();
    expect(
      wrapper.find('[data-test="alternate-add"]').attributes('disabled')
    ).toBeDefined();
    expect(wrapper.text()).toContain('Confirma tu correo');
  });
});

import { frontendURL } from '../../../../helper/URLHelper';

const SettingsContent = () => import('../Wrapper.vue');
const BusinessProfile = () => import('./BusinessProfile.vue');

// Ajustes › Tu empresa (Plan-Organizador-Sectores; solo administradores).
export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/settings/business'),
      component: SettingsContent,
      props: {
        headerTitle: 'BUSINESS_PROFILE.HEADER',
        icon: 'building-bank',
        showNewButton: false,
      },
      meta: { permissions: ['administrator'] },
      children: [
        {
          path: '',
          name: 'business_profile',
          component: BusinessProfile,
          meta: { permissions: ['administrator'] },
        },
      ],
    },
  ],
};

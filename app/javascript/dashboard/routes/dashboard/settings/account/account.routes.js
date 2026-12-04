import { frontendURL } from '../../../../helper/URLHelper';
const SettingsContent = () => import('../Wrapper.vue');

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/settings/general'),
      meta: {
        permissions: ['administrator'],
      },
      component: SettingsContent,
      props: {
        headerTitle: 'GENERAL_SETTINGS.TITLE',
        icon: 'briefcase',
        showNewButton: false,
      },
      // Desde 2026-12-01 la configuración de la cuenta vive en Ajustes › Tu empresa (pestañas Datos, Marca y
      // Asistente): la liga de antes lleva a «Datos».
      children: [
        {
          path: '',
          name: 'general_settings_index',
          meta: {
            permissions: ['administrator'],
          },
          redirect: to => ({
            name: 'business_profile',
            params: to.params,
            query: { section: 'general' },
          }),
        },
      ],
    },
  ],
};

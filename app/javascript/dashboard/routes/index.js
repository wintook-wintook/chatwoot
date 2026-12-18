import { capabilityOffRoute, needsAccount } from '../helper/routeCapabilities';
import { distributorBlocked, getUserAccess } from '../helper/accessHelper';
import { alternateBlockedRoute } from '../helper/alternateAccounts';
import VueRouter from 'vue-router';

import { frontendURL } from '../helper/URLHelper';
import dashboard from './dashboard/dashboard.routes';
import store from '../store';
import { validateLoggedInRoutes } from '../helper/routeHelpers';
import AnalyticsHelper from '../helper/AnalyticsHelper';
import { buildPermissionsFromRouter } from '../helper/permissionsHelper';

const routes = [...dashboard.routes];

export const router = new VueRouter({ mode: 'history', routes });
export const routesWithPermissions = buildPermissionsFromRouter(routes);

// @tickets_cases — al ENTRAR a la app (iniciar sesión o abrirla, no al navegar
// dentro), cada usuario aterriza donde eligió en su perfil: «Inicio» (Mi resumen,
// por defecto), Conversaciones o Mi día. Hacer clic en Conversaciones sigue
// llevando a Conversaciones: solo cuenta la primera navegación.
const LANDING_PAGES = {
  summary: { name: 'my_summary' },
  my_day: { name: 'my_summary', query: { tab: 'my_day' } },
  conversations: null,
};

export const landingRoute = (to, from, user) => {
  if (to.name !== 'home' || (from && from.name)) return null;
  const choice =
    (user && user.ui_settings && user.ui_settings.landing_page) || 'summary';
  const page =
    LANDING_PAGES[choice] === undefined
      ? LANDING_PAGES.summary
      : LANDING_PAGES[choice];
  if (!page) return null;
  return { ...page, params: { accountId: to.params.accountId } };
};

export const validateAuthenticateRoutePermission = (
  to,
  next,
  { getters },
  from = null
) => {
  const { isLoggedIn, getCurrentUser: user } = getters;

  // Portal de Dali: sin sesión, al entrar regresa a Dali; /app/dali abre el de su empresa activa.
  const toDali = to.name === 'dali_entry' || to.name === 'dali_app';
  if (!isLoggedIn) {
    const login = toDali ? '/app/login?redirect=dali' : '/app/login';
    window.location = login;
    return login;
  }

  if (to.name === 'dali_entry') {
    return next(frontendURL(`accounts/${user.account_id}/dali`));
  }

  if (!to.name) {
    return next(frontendURL(`accounts/${user.account_id}/dashboard`));
  }

  // Cuentas alternas: solo se entra desde el selector de empresa (escogiendo el rol).
  const alternateBlocked = alternateBlockedRoute(
    user,
    to.params && to.params.accountId
  );
  if (alternateBlocked) return next(frontendURL(alternateBlocked));

  const landing = landingRoute(to, from, user);
  if (landing) return next(landing);

  // Distribuidor (2026-12-03): lo que no le toca no se abre por liga.
  const accountId = Number(to.params && to.params.accountId) || user.account_id;
  if (distributorBlocked(getUserAccess(user, accountId), to.name)) {
    return next(frontendURL(`accounts/${accountId}/start`));
  }

  // Plan-Organizador-Sectores §8 — una capacidad apagada no se abre por liga.
  const off = capabilityOffRoute(to, getters['accounts/hasCapability']);
  if (off) return next(off);

  const nextRoute = validateLoggedInRoutes(to, getters.getCurrentUser);
  return nextRoute ? next(frontendURL(nextRoute)) : next();
};

export const initalizeRouter = () => {
  const userAuthentication = store.dispatch('setUser');

  router.beforeEach((to, from, next) => {
    AnalyticsHelper.page(to.name || '', {
      path: to.path,
      name: to.name,
    });

    userAuthentication.then(async () => {
      // Liga en frío a la pantalla de una capacidad: primero la cuenta, para saber si está apagada.
      if (needsAccount(to, store.getters['accounts/getAccount'])) {
        try {
          await store.dispatch('accounts/get');
        } catch (e) {
          // sin cuenta se deja pasar, como antes (el servidor también la revisa)
        }
      }
      return validateAuthenticateRoutePermission(to, next, store, from);
    });
  });
};

export default router;

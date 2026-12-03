// CrmZeus — módulo traído de CRMZeus: organizaciones, artículos, cotizaciones (lista, alta y edición) y catálogos.
import { frontendURL } from '../../../helper/URLHelper';

const AGENT = { permissions: ['administrator', 'agent'] };

export const routes = [
  {
    path: frontendURL('accounts/:accountId/crm-zeus'),
    redirect: to => ({
      name: 'crmzeus_articles',
      params: { accountId: to.params.accountId },
    }),
  },
  // Organizaciones viejas de Zeus ocultas (2026-12-02): sus domicilios ya son de
  // las organizaciones de Kontrolya y la pantalla vieja daba error 500 al guardar.
  // Las ligas viejas llevan a Clientes › Organizaciones. Se quita del todo
  // después de hablar con Luis.
  ...[
    ['organizations', 'crmzeus_organizations'],
    ['organizations/new', 'crmzeus_organization_new'],
    ['organizations/:organizationId', 'crmzeus_organization_edit'],
  ].map(([path, name]) => ({
    path: frontendURL(`accounts/:accountId/crm-zeus/${path}`),
    name,
    meta: AGENT,
    redirect: to => ({
      name: 'organizations_list',
      params: { accountId: to.params.accountId },
    }),
  })),
  {
    path: frontendURL('accounts/:accountId/crm-zeus/articles'),
    name: 'crmzeus_articles',
    meta: AGENT,
    component: () => import('../../../views/crmZeus/Articles.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/crm-zeus/articles/new'),
    name: 'crmzeus_article_new',
    meta: AGENT,
    component: () => import('../../../views/crmZeus/ArticleForm.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/crm-zeus/articles/:articleId'),
    name: 'crmzeus_article_edit',
    meta: AGENT,
    component: () => import('../../../views/crmZeus/ArticleForm.vue'),
    props: route => ({ articleId: String(route.params.articleId) }),
  },
  {
    path: frontendURL('accounts/:accountId/crm-zeus/quotes'),
    name: 'crmzeus_quotes',
    meta: AGENT,
    component: () => import('../../../views/crmZeus/Quotes.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/crm-zeus/quotes/new'),
    name: 'crmzeus_quote_new',
    meta: AGENT,
    component: () => import('../../../views/crmZeus/QuoteForm.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/crm-zeus/quotes/:quoteId'),
    name: 'crmzeus_quote_edit',
    meta: AGENT,
    component: () => import('../../../views/crmZeus/QuoteForm.vue'),
    props: route => ({ quoteId: String(route.params.quoteId) }),
  },
  {
    path: frontendURL('accounts/:accountId/crm-zeus/catalogs'),
    name: 'crmzeus_catalogs',
    meta: AGENT,
    component: () => import('../../../views/crmZeus/Catalogs.vue'),
  },
];

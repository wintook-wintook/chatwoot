// 2026-12-17 — abre la Lista en los casos que suma una cifra de un Dashboard o de
// Mi negocio, para que la lista dé el mismo número: de todos, sin Uso interno, con
// el tipo, responsable, equipo y fechas de la cifra, y sin filtros que hubieran
// quedado. Se deja en el estado que la Lista recupera al abrir (caseClasses).
import { CLASS_VIEW_ROUTES, loadCaseState, saveCaseState } from './caseClasses';
import { emptyFineFilters } from './caseFilters';
import { dayString } from './caseMetricsPeriod';

// Fechas de un período de las métricas (`to` exclusivo) → filtro de fecha de la Lista.
export const periodFilter = (dateField, range) =>
  range
    ? {
        dateField,
        preset: 'custom',
        from: dayString(range.from),
        to: dayString(new Date(range.to.getTime() - 1)),
      }
    : {};

// Opciones: caseTypeId, assigneeId, teamId, currency · status (Soporte: pending |
// closed) · result (Comercial: open | won | lost…) · stage (Órdenes y Proyectos) ·
// alert (el aviso rojo: vencidos) · committed · commitment ('no') · dateField +
// preset + from + to.
export const caseListState = (saved = {}, caseClass = 'support', opts = {}) => {
  const { result = 'open', stage = 'open', status = 'pending' } = opts;
  const staged = ['work_order', 'project'].includes(caseClass);
  return {
    scope: 'all',
    sla: !!opts.alert,
    committed: !!opts.committed,
    noNextStep: false,
    agent: '',
    search: '',
    type: opts.caseTypeId ? Number(opts.caseTypeId) : '',
    fine: {
      ...emptyFineFilters(),
      internal_use: 'exclude',
      assignee_id: opts.assigneeId || '',
      team_id: opts.teamId || '',
      currency: opts.currency || '',
      commitment: opts.commitment || '',
      ...(opts.preset
        ? {
            date_field: opts.dateField || 'close',
            date_preset: opts.preset,
            date_from: opts.from || '',
            date_to: opts.to || '',
          }
        : {}),
    },
    list: {
      ...(saved.list || {}),
      status,
      outcome: caseClass === 'commercial' ? result : '',
      stage: staged ? stage : '',
      currentPage: 1,
      viewId: '',
    },
  };
};

// El tipo se comparte entre Lista, Tablero y Dashboard. Al abrir la lista de un tipo
// desde una cifra se anota cuál tenía el Dashboard, para que al regresar siga
// como estaba; si en la lista eligió otro tipo, manda ese.
export const dashboardType = ({ type = '', metrics = {} } = {}) => {
  const { drill } = metrics || {};
  return drill && String(drill.to) === String(type) ? drill.from : type ?? '';
};

export const openCaseList = (router, accountId, caseClass, opts) => {
  const saved = loadCaseState(accountId, caseClass);
  const state = caseListState(saved, caseClass, opts);
  const drill = { from: dashboardType(saved), to: state.type };
  saveCaseState(accountId, caseClass, {
    ...state,
    metrics: { ...(saved.metrics || {}), drill },
  });
  router.push({
    name: CLASS_VIEW_ROUTES.list,
    params: { accountId, caseClass },
  });
};

import { caseListState, dashboardType, periodFilter } from '../caseListLinks';
import { committedApplies, fineFiltersToParams } from '../caseFilters';

describe('caseListLinks', () => {
  it('deja solo los filtros de la cifra: ni «Cierre vencido» ni lo que hubiera quedado', () => {
    const state = caseListState(
      {
        sla: true,
        noNextStep: true,
        list: { outcome: 'won', perPage: 50, currentPage: 4, viewId: 9 },
      },
      'commercial',
      {
        committed: true,
        caseTypeId: 3,
        assigneeId: 7,
        teamId: 2,
        currency: 'MXN',
      }
    );
    expect(state).toMatchObject({
      scope: 'all',
      sla: false,
      committed: true,
      noNextStep: false,
      agent: '',
      type: 3,
      list: { outcome: 'open', currentPage: 1, perPage: 50, viewId: '' },
    });
    expect(fineFiltersToParams(state.fine, 'commercial', 'all')).toEqual({
      assignee_id: 7,
      team_id: 2,
      currency: 'MXN',
      internal_use: 'exclude',
    });
  });

  it('lo ganado del período: por el día en que se ganó, hasta el último día', () => {
    const range = {
      from: new Date(2026, 10, 1),
      to: new Date(2026, 11, 1),
    };
    const { fine, list } = caseListState({}, 'commercial', {
      result: 'won',
      ...periodFilter('closed', range),
    });
    expect(list.outcome).toBe('won');
    expect(
      fineFiltersToParams(fine, 'commercial', 'all', { outcome: 'won' })
    ).toEqual({
      closed_from: '2026-11-01',
      closed_to: '2026-11-30',
      internal_use: 'exclude',
    });
  });

  it('Órdenes y Proyectos usan la etapa; Soporte, el estado', () => {
    expect(
      caseListState({}, 'work_order', { stage: 'finished' }).list
    ).toMatchObject({ stage: 'finished', outcome: '' });
    expect(caseListState({}, 'support', { alert: true })).toMatchObject({
      sla: true,
      list: { status: 'pending', stage: '', outcome: '' },
    });
  });

  it('al regresar, el Dashboard conserva su tipo (salvo que en la lista elija otro)', () => {
    const metrics = { drill: { from: '', to: 3 } };
    expect(dashboardType({ type: 3, metrics })).toBe('');
    expect(dashboardType({ type: 8, metrics })).toBe(8);
    expect(dashboardType({ type: 8 })).toBe(8);
    expect(dashboardType()).toBe('');
  });

  it('«Solo comprometidas» no aplica en Ganadas, Perdidas ni Canceladas', () => {
    const on = r => committedApplies('commercial', r);
    expect(['', 'open', 'active', 'postponed'].map(on)).toEqual(
      Array(4).fill(true)
    );
    expect(['won', 'lost', 'cancelled'].map(on)).toEqual(Array(3).fill(false));
    expect(committedApplies('support')).toBe(false);
  });
});

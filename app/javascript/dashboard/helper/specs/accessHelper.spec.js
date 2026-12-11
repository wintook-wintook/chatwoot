import {
  allowedAssigneeTabs,
  areaForRoute,
  canDispatch,
  canDo,
  canSeeArea,
  getUserAccess,
  canWriteConversation,
  assignableAgentsFor,
} from '../accessHelper';
import { getSidebarItemsV2 } from 'dashboard/components/layout/config/sidebarItems/v2';

const seller = {
  role: 'seller',
  areas: {
    sales: 'own',
    service: 'none',
    reports: 'none',
    conversations: 'own',
  },
  actions: { take_unassigned: true, reassign: false },
};

describe('accessHelper (Plan-Roles-Permisos)', () => {
  it('sin datos de rol no esconde nada', () => {
    const access = getUserAccess({ accounts: [{ id: 1 }] }, 1);
    expect(canSeeArea(access, 'settings')).toBe(true);
    expect(canDo(access, 'reassign')).toBe(true);
  });

  it('Despacho solo para quien asigna y ve todo Servicio o Ventas', () => {
    expect(canDispatch(seller)).toBe(false);
    const supervisor = {
      role: 'supervisor',
      areas: { service: 'all', sales: 'all' },
      actions: { reassign: true },
    };
    expect(canDispatch(supervisor)).toBe(true);
    expect(canDispatch({ ...supervisor, actions: { reassign: false } })).toBe(
      false
    );
  });

  it('lee el rol de la cuenta del perfil', () => {
    const user = { accounts: [{ id: 1, access: seller }] };
    const access = getUserAccess(user, 1);
    expect(canSeeArea(access, 'sales')).toBe(true);
    expect(canSeeArea(access, 'service')).toBe(false);
    expect(canDo(access, 'reassign')).toBe(false);
  });

  it('con «solo lo suyo» quita «Todas» y deja «No asignadas» si puede tomarlas', () => {
    const tabs = ['mine', 'unassigned', 'all'];
    expect(allowedAssigneeTabs(seller, 'sales', tabs)).toEqual([
      'mine',
      'unassigned',
    ]);
    const noTake = { ...seller, actions: { take_unassigned: false } };
    expect(allowedAssigneeTabs(noTake, 'sales', tabs)).toEqual(['mine']);
    expect(
      allowedAssigneeTabs({ role: 'administrator' }, 'sales', tabs)
    ).toEqual(tabs);
  });

  it('ubica el área de una ruta con el menú v2', () => {
    const { secondaryMenu } = getSidebarItemsV2(1, {
      name: 'contacts_dashboard',
      params: {},
    });
    expect(
      areaForRoute({ name: 'contacts_dashboard', params: {} }, secondaryMenu)
    ).toBe('clients');
    expect(
      areaForRoute(
        {
          name: 'gestorTickets_class_list',
          params: { caseClass: 'commercial' },
        },
        secondaryMenu
      )
    ).toBe('sales');
    expect(
      areaForRoute({ name: 'my_summary', params: {} }, secondaryMenu)
    ).toBe(null);
  });

  it('con Conversaciones en «Ve todo (sin cambiar)» no escribe (salvo en Interno)', () => {
    const viewer = {
      role: 'seller',
      areas: { conversations: 'view' },
      actions: {},
    };
    const chat = { id: 1, additional_attributes: {} };
    const internal = {
      id: 2,
      additional_attributes: { internal: { kind: 'team' } },
    };
    expect(canWriteConversation(viewer, chat)).toBe(false);
    expect(canWriteConversation(viewer, internal)).toBe(true);
    const own = { ...viewer, areas: { conversations: 'own' } };
    expect(canWriteConversation(own, chat)).toBe(true);
    expect(canWriteConversation({ role: 'administrator' }, chat)).toBe(true);
  });

  it('sin «Asignar a otra persona» solo se asigna a sí mismo', () => {
    const agents = [{ id: null }, { id: 7 }, { id: 9 }];
    const agentRole = {
      role: 'seller',
      areas: {},
      actions: { reassign: false, take_unassigned: true },
    };
    expect(assignableAgentsFor(agentRole, agents, 7, null)).toEqual([
      { id: 7 },
    ]);
    expect(assignableAgentsFor(agentRole, agents, 7, 7)).toEqual([{ id: 7 }]);
    expect(assignableAgentsFor(agentRole, agents, 7, 9)).toEqual([]);
    const noTake = {
      ...agentRole,
      actions: { reassign: false, take_unassigned: false },
    };
    expect(assignableAgentsFor(noTake, agents, 7, null)).toEqual([]);
    const boss = { ...agentRole, actions: { reassign: true } };
    expect(assignableAgentsFor(boss, agents, 7, 9)).toEqual(agents);
  });
});

import CreateEventModal from '../CreateEventModal.vue';

// 2026-12-07 — Concluir, quién cambia la tarea agendada e «Interno» sin perder a los del equipo.
const { methods, computed } = CreateEventModal;

const canEdit = (agendaItem, schedulableIds = []) =>
  computed.canEditItem.call({ agendaItem, schedulableIds });

describe('CreateEventModal · Concluir y permisos', () => {
  it('Concluir: solo si sigue agendada y la puedo cambiar', () => {
    const item = { status: 'scheduled', can_edit: true };
    expect(
      computed.canConclude.call({
        agendaItem: item,
        canEditItem: canEdit(item),
      })
    ).toBe(true);
    const held = { status: 'held', can_edit: true };
    expect(
      computed.canConclude.call({
        agendaItem: held,
        canEditItem: canEdit(held),
      })
    ).toBe(false);
    expect(
      computed.canConclude.call({ agendaItem: null, canEditItem: true })
    ).toBe(false);
  });

  it('la cambia el responsable / Agenda en «Todo» (can_edit) o con «Hacer cambios» del responsable', () => {
    expect(canEdit(null)).toBe(true);
    expect(canEdit({ status: 'scheduled', can_edit: true })).toBe(true);
    const ajena = {
      status: 'scheduled',
      can_edit: false,
      organizer: { id: 4 },
    };
    expect(canEdit(ajena)).toBe(false);
    expect(canEdit(ajena, [4])).toBe(true);
    expect(canEdit({ ...ajena, status: 'no_show' }, [4])).toBe(false);
  });

  it('quien no la puede cambiar ve la descripción de solo lectura', () => {
    expect(
      computed.descriptionReadOnly.call({ agendaItem: {}, canEditItem: false })
    ).toBe(true);
    expect(
      computed.descriptionReadOnly.call({ agendaItem: {}, canEditItem: true })
    ).toBe(false);
  });

  it('la descripción larga se puede ver completa', () => {
    const long = Array.from({ length: 20 }, (_, i) => `línea ${i}`).join('\n');
    expect(computed.descriptionLong.call({ form: { description: long } })).toBe(
      true
    );
    expect(
      computed.descriptionRows.call({
        form: { description: long },
        descExpanded: false,
      })
    ).toBe(8);
    expect(
      computed.descriptionRows.call({
        form: { description: long },
        descExpanded: true,
      })
    ).toBe(20);
  });
});

describe('CreateEventModal · Interno no quita a los del equipo', () => {
  const agents = [
    { id: 1, email: 'yo@x.com' },
    { id: 4, email: 'andres@x.com' },
    { id: 5, email: 'mario@x.com' },
  ];

  it('si deja de ser tarea agendada, pasan a invitados; al volver, regresan como participantes', () => {
    const ctx = {
      agents,
      participantsOrganizerId: 1,
      participantIds: [4, 5],
      attendees: ['cliente@x.com'],
    };
    methods.movePeople.call(ctx, false);
    expect(ctx.participantIds).toEqual([]);
    expect(ctx.attendees).toEqual([
      'cliente@x.com',
      'andres@x.com',
      'mario@x.com',
    ]);
    methods.movePeople.call(ctx, true);
    expect(ctx.participantIds).toEqual([4, 5]);
    expect(ctx.attendees).toEqual(['cliente@x.com']);
  });

  it('un evento de Google interno se ofrece «solo en Google» y no requiere cliente', () => {
    expect(
      computed.showGoogleOnlyToggle.call({
        isGoogleEvent: true,
        agendaItem: null,
        isAllDayEvent: false,
        internal: true,
      })
    ).toBe(true);
    expect(
      computed.googleOnlyInternal.call({
        internal: true,
        form: { all_day: false },
        isGoogleEvent: true,
        googleOnly: false,
      })
    ).toBe(false);
  });
});

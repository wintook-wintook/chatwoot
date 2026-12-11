import CreateEventModal from '../CreateEventModal.vue';

// Plan-Agenda — el formulario del calendario: qué guarda en cada caso.
const { methods, computed } = CreateEventModal;

const context = (overrides = {}) => ({
  ...methods,
  ...overrides.methods,
  form: {
    type: 'event',
    summary: 'Visita',
    description: '',
    calendar_id: 'primary',
    start_time: '2026-11-10T10:00',
    end_time: '2026-11-10T11:00',
    due_date: '2026-11-10',
    ...overrides.form,
  },
  attendees: [],
  attendeeInputValue: '',
  address: '',
  isVisit: false,
  contact: null,
  caseId: '',
  needsClient: true,
  isAgenda: true,
  agendaItem: null,
  isEditing: false,
  isGoogleEvent: false,
  editEvent: null,
  showAlert: vi.fn(),
  $t: key => key,
  $emit: vi.fn(),
  $store: { dispatch: vi.fn().mockResolvedValue() },
  ...overrides.data,
});

describe('CreateEventModal (agenda)', () => {
  it('no guarda sin contacto ni caso', async () => {
    const ctx = context();
    await methods.submit.call(ctx);

    expect(ctx.$store.dispatch).not.toHaveBeenCalled();
    expect(ctx.showAlert).toHaveBeenCalledWith(
      'GOOGLE_CALENDAR.AGENDA_LINK.CLIENT_REQUIRED'
    );
  });

  it('sin título no guarda y lo dice', async () => {
    const ctx = context({
      data: { contact: { id: 7 } },
      form: { summary: '  ' },
    });
    await methods.submit.call(ctx);

    expect(ctx.$store.dispatch).not.toHaveBeenCalled();
    expect(ctx.showAlert).toHaveBeenCalledWith(
      'GOOGLE_CALENDAR.AGENDA_LINK.TITLE_REQUIRED'
    );
  });

  it('si el servidor rechaza, muestra su motivo', async () => {
    const ctx = context({ data: { contact: { id: 7 } } });
    ctx.$store.dispatch.mockRejectedValue({
      response: { data: { error: ['Ese evento ya tiene una tarea'] } },
    });
    await methods.submit.call(ctx);

    expect(ctx.showAlert).toHaveBeenCalledWith('Ese evento ya tiene una tarea');
  });

  it('con hora crea una tarea agendada de Kontrolya con su contacto y su caso', async () => {
    const ctx = context({ data: { contact: { id: 7 }, caseId: 3 } });
    await methods.submit.call(ctx);

    expect(ctx.$store.dispatch).toHaveBeenCalledWith(
      'googleCalendar/createAgendaItem',
      expect.objectContaining({
        title: 'Visita',
        contact_id: 7,
        case_ticket_id: 3,
      })
    );
  });

  it('interno de todo el día sigue yendo solo a Google', async () => {
    const ctx = context({ data: { needsClient: false, isAgenda: false } });
    await methods.submit.call(ctx);

    expect(ctx.$store.dispatch).toHaveBeenCalledWith(
      'googleCalendar/createEvent',
      expect.objectContaining({ summary: 'Visita' })
    );
  });

  it('un evento de Google se guarda y su tarea nace ligada a él', async () => {
    const ctx = context({
      data: {
        contact: { id: 7 },
        isEditing: true,
        isGoogleEvent: true,
        editEvent: { id: 'evt1' },
      },
    });
    await methods.submit.call(ctx);

    expect(ctx.$store.dispatch.mock.calls.map(call => call[0])).toEqual([
      'googleCalendar/updateEvent',
      'googleCalendar/createAgendaItem',
    ]);
    expect(ctx.$store.dispatch.mock.calls[1][1]).toMatchObject({
      google_event_id: 'evt1',
      contact_id: 7,
    });
  });

  it('un evento de Google de todo el día no pide contacto ni crea tarea', () => {
    const ctx = { isGoogleEvent: true, editEvent: { allDay: true } };
    const isAllDayEvent = computed.isAllDayEvent.call(ctx);

    expect(isAllDayEvent).toBe(true);
    expect(
      computed.isAgenda.call({
        agendaItem: null,
        internal: false,
        isAllDayEvent,
      })
    ).toBe(false);
  });

  // 2026-12-02 — «Interno, sin cliente» es tarea agendada (participantes, avisos, Google).
  it('interno nuevo con hora es tarea agendada sin cliente; solo en Google si es de todo el día o ya era de Google', () => {
    const isAgenda = ctx =>
      computed.isAgenda.call({
        agendaItem: null,
        isAllDayEvent: false,
        ...ctx,
        googleOnlyInternal: computed.googleOnlyInternal.call({
          form: { all_day: false },
          isGoogleEvent: false,
          ...ctx,
        }),
      });
    expect(isAgenda({ internal: true })).toBe(true);
    expect(isAgenda({ internal: true, form: { all_day: true } })).toBe(false);
    // 2026-12-07 — un evento de Google interno se liga como tarea, salvo «solo en Google».
    expect(isAgenda({ internal: true, isGoogleEvent: true })).toBe(true);
    expect(
      isAgenda({ internal: true, isGoogleEvent: true, googleOnly: true })
    ).toBe(false);
    expect(
      computed.needsClient.call({
        agendaItem: null,
        isAgenda: true,
        internal: true,
      })
    ).toBe(false);
  });

  it('interno crea la tarea agendada sin cliente y con los del equipo', async () => {
    const ctx = context({
      data: {
        internal: true,
        needsClient: false,
        contact: { id: 7 },
        participantIds: [4, 5],
        scheduleFor: '',
      },
    });
    await methods.submit.call(ctx);

    const [action, payload] = ctx.$store.dispatch.mock.calls[0];
    expect(action).toBe('googleCalendar/createAgendaItem');
    expect(payload).toMatchObject({ title: 'Visita', participant_ids: [4, 5] });
    expect(payload.contact_id).toBeUndefined();
    expect(payload.organization_id).toBeUndefined();
  });

  it('con solo la organización elegida, la manda a ella', async () => {
    const ctx = context({ data: { organization: { id: 9 } } });
    await methods.submit.call(ctx);

    expect(ctx.$store.dispatch).toHaveBeenCalledWith(
      'googleCalendar/createAgendaItem',
      expect.objectContaining({ organization_id: 9, contact_id: undefined })
    );
  });

  it('solo ofrece casos si hay contacto u organización y aún no tiene caso', () => {
    const base = { isAgenda: true, agendaItem: null };
    expect(computed.canChooseCase.call({ ...base, contact: null })).toBeFalsy();
    expect(
      computed.canChooseCase.call({ ...base, contact: { id: 1 } })
    ).toBeTruthy();
    expect(
      computed.canChooseCase.call({
        ...base,
        organization: { id: 1 },
        agendaItem: { case_ticket: { id: 2 } },
      })
    ).toBeFalsy();
  });
});

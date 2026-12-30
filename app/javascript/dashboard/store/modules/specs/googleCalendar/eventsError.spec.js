import axios from 'axios';
import store from '../../googleCalendar';

// GO0 — la pantalla dice por qué no se ven los eventos.
global.axios = axios;
vi.mock('axios');

const fetchWith = async setup => {
  const commit = vi.fn();
  setup();
  await store.actions.fetchEvents({ commit });
  return commit;
};
const reject = data =>
  axios.get.mockRejectedValue({ response: { status: 422, data } });

describe('googleCalendar · eventos que no se pueden leer', () => {
  it('guarda el motivo y sigue como conectado', async () => {
    const commit = await fetchWith(() =>
      reject({ error: 'x', reason: 'reconnect', google_email: 'a@x.com' })
    );
    expect(commit).toHaveBeenCalledWith('SET_EVENTS_ERROR', 'reconnect');
    expect(commit).toHaveBeenCalledWith('SET_CALENDAR_CONNECTED', {
      connected: true,
      googleEmail: 'a@x.com',
    });
  });

  it('sin cuenta conectada no es un error', async () => {
    const commit = await fetchWith(() =>
      reject({ error: 'Google Calendar not connected' })
    );
    expect(commit).toHaveBeenCalledWith('SET_EVENTS_ERROR', null);
    expect(commit).toHaveBeenCalledWith('SET_CALENDAR_UI_FLAG', {
      isFetching: false,
    });
  });

  it('avisa si falló alguno y lo quita cuando todo va bien', async () => {
    let commit = await fetchWith(() =>
      axios.get.mockResolvedValue({ data: { failed_calendars: ['casa'] } })
    );
    expect(commit).toHaveBeenCalledWith('SET_EVENTS_ERROR', 'partial');
    commit = await fetchWith(() => axios.get.mockResolvedValue({ data: {} }));
    expect(commit).toHaveBeenCalledWith('SET_EVENTS_ERROR', null);
  });
});

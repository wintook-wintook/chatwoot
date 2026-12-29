import motor2AgentsAPI from '../motor2Agents';

describe('#Motor2AgentsAPI', () => {
  const originalAxios = window.axios;
  const axiosMock = { get: vi.fn(() => Promise.resolve()) };

  beforeEach(() => {
    window.axios = axiosMock;
    axiosMock.get.mockClear();
  });

  afterEach(() => {
    window.axios = originalAxios;
  });

  // La configuración de ApiClient (`this.options`) tapaba el método y la ficha no abría.
  it('pide lo que la cuenta le puede dar al agente, con su bandeja', () => {
    motor2AgentsAPI.formOptions(5);
    expect(axiosMock.get).toHaveBeenCalledWith(
      '/api/v1/motor2_agents/options',
      {
        params: { inbox_id: 5 },
      }
    );
  });

  it('sin bandeja, no manda el parámetro', () => {
    motor2AgentsAPI.formOptions(null);
    expect(axiosMock.get).toHaveBeenCalledWith(
      '/api/v1/motor2_agents/options',
      {
        params: {},
      }
    );
  });
});

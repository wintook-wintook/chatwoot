import { useAlert } from 'dashboard/composables';
import { aiAgentsOn, showAiAgentsOff } from '../aiAgentsModule';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

describe('aiAgentsModule', () => {
  const getters = caps => ({
    'accounts/hasCapability': (id, key) => caps.includes(key) && id === 7,
  });

  it('dice si la cuenta tiene el módulo Agentes de IA', () => {
    expect(aiAgentsOn(getters(['ai_agents']), '7')).toBe(true);
    expect(aiAgentsOn(getters(['surveys']), 7)).toBe(false);
  });

  const vm = role => ({
    $store: { getters: { getCurrentRole: role, getCurrentAccountId: 7 } },
    $router: { push: vi.fn() },
    $t: key => key,
  });

  it('al Administrador solo le avisa dónde se prende (no lo mueve)', () => {
    useAlert.mockClear();
    const admin = vm('administrator');
    showAiAgentsOff(admin);
    expect(admin.$router.push).not.toHaveBeenCalled();
    expect(useAlert).toHaveBeenCalledWith(
      'ASSISTANT.AI_FOLLOW_UP.MODULE_ADMIN'
    );
  });

  it('a los demás solo les avisa que lo consulten', () => {
    useAlert.mockClear();
    const agent = vm('agent');
    showAiAgentsOff(agent);
    expect(agent.$router.push).not.toHaveBeenCalled();
    expect(useAlert).toHaveBeenCalledWith('ASSISTANT.AI_FOLLOW_UP.MODULE_ASK');
  });

  it('las campañas por WhatsApp usan sus propios textos', () => {
    useAlert.mockClear();
    showAiAgentsOff(vm('agent'), 'CAMPAIGNS2.CHANNEL');
    expect(useAlert).toHaveBeenCalledWith('CAMPAIGNS2.CHANNEL.MODULE_ASK');
  });
});

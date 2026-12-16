// Módulo «Agentes de IA» (2026-12-16): «Delegar seguimiento» (conversación, caso, contacto y el combo «Agente IA»)
// es parte del módulo; también las campañas por WhatsApp (por correo, sin límite). Sin él, el botón sigue a la vista con candado y al pulsarlo solo sale un aviso de que el módulo
// no está activo (nadie se mueve de su pantalla): al Administrador le dice dónde se prende y a los demás que lo
// consulten con su Administrador. El servidor también lo rechaza.
import { useAlert } from 'dashboard/composables';

export const AI_AGENTS = 'ai_agents';

// Sin la cuenta a la mano (getter que no existe), como antes: prendido.
export const aiAgentsOn = (getters, accountId) => {
  const has = getters && getters['accounts/hasCapability'];
  return typeof has !== 'function' || has(Number(accountId), AI_AGENTS);
};

// vm: el componente (usa $store y $t). base: dónde están los textos MODULE_ADMIN y MODULE_ASK
// (por omisión, los de «Delegar seguimiento»; las campañas por WhatsApp traen los suyos).
export const showAiAgentsOff = (vm, base = 'ASSISTANT.AI_FOLLOW_UP') => {
  const admin = vm.$store.getters.getCurrentRole === 'administrator';
  useAlert(vm.$t(`${base}.${admin ? 'MODULE_ADMIN' : 'MODULE_ASK'}`));
};

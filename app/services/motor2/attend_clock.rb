# frozen_string_literal: true

# Motor 2.0 — al pasar la plática a una persona (agentes listos y campañas): queda la entrega (handed_off_at, para que la
# IA se calle cuando entre la persona) y la conversación espera a una persona (Motor2::HandoffAssign.waiting!).
# Quién avisa y escala si nadie le escribe: SOLO el escalamiento de la bandeja (Conversations::Escalation), desde
# 2026-12-15. Antes cada agente o campaña tenía su plazo («Al pasarlo, ¿en cuánto tiempo le debe escribir alguien?»,
# attend_hours); se quitó para que se herede de la bandeja y no haya dos lugares que decidan lo mismo. attend_hours
# guardado en agentes de antes ya no se usa. En la pantalla: READY_AGENTS InboxEscalation (si la bandeja lo tiene o no).
module Motor2::AttendClock
  module_function

  def start(tracking, conversation, _function = nil)
    Motor2::HandoffAssign.waiting!(conversation) # el escalamiento de la bandeja cuenta desde aquí
    return unless conversation

    now = Time.current
    tracking.update_columns(handed_off_at: now, updated_at: now) # rubocop:disable Rails/SkipsModelValidations
  end
end

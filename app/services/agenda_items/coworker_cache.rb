# frozen_string_literal: true

# Agenda (2026-12-07) — al crear, cambiar o cancelar una tarea agendada, lo guardado (2 min) del
# calendario de Google de su responsable y de sus participantes deja de servir: quien los mira
# en «Compañeros» ve el cambio en la siguiente consulta (GoogleCalendarCoworkerService.clear_cache_for).
class AgendaItems::CoworkerCache
  def self.clear(meeting)
    user_ids = [meeting.organizer_id, *meeting.participants.pluck(:user_id)].compact.uniq
    UserCalendarIntegration.where(account_id: meeting.account_id, user_id: user_ids).pluck(:google_email).each do |email|
      GoogleCalendarCoworkerService.clear_cache_for(email)
    end
  rescue StandardError => e
    Rails.logger.warn("[Agenda] CoworkerCache #{meeting&.id}: #{e.message}")
  end
end

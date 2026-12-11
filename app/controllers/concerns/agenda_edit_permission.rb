# frozen_string_literal: true

# Agenda (2026-12-07) — quién puede cambiar una tarea agendada (mover fecha y hora, título,
# descripción, concluirla, cancelarla):
#   · su responsable;
#   · quien tiene la Agenda en «Todo» (no «Ver» ni «Solo lo suyo»);
#   · a quien el responsable le dio «Hacer cambios» en su Google Calendar (GoogleCalendarScheduleGuard,
#     se pregunta a Google en ese momento).
# Ser participante no basta: el participante dice «No puedo ir».
module AgendaEditPermission
  extend ActiveSupport::Concern

  private

  def agenda_all?
    access_grant.writable?(:agenda) && !access_grant.own?(:agenda)
  end

  # Sin preguntar a Google (para listas y el calendario): responsable o Agenda en «Todo».
  def agenda_editable_locally?(meeting)
    meeting.organizer_id == current_user.id || agenda_all?
  end

  def agenda_editable?(meeting)
    agenda_editable_locally?(meeting) || google_schedule_permission?(meeting.organizer_id)
  end

  # La ve quien participa, quien ve la Agenda de todos o quien la puede cambiar.
  def agenda_visible?(meeting)
    meeting.organizer_id == current_user.id || meeting.participant?(current_user) ||
      (access_grant.allowed?(:agenda) && !access_grant.own?(:agenda)) || agenda_editable?(meeting)
  end

  # Lo que se agrega al JSON de la tarea agendada. can_edit: sin preguntar a Google (responsable o Agenda
  # en «Todo») salvo que ya se sepa; la pantalla suma el «Hacer cambios» de Google que conoce por
  # «Compañeros» y el servidor lo vuelve a revisar al guardar.
  def agenda_item_extras(meeting, can_edit = nil)
    client = meeting.client_contact || meeting.client_organization
    { meeting_url: meeting.meeting_url, client_name: client&.name,
      can_edit: can_edit.nil? ? agenda_editable_locally?(meeting) : can_edit }
  end

  # Una pregunta a Google por responsable en la misma petición.
  def google_schedule_permission?(organizer_id)
    return false if organizer_id.blank?

    @google_schedule_permission ||= {}
    return @google_schedule_permission[organizer_id] if @google_schedule_permission.key?(organizer_id)

    @google_schedule_permission[organizer_id] =
      GoogleCalendarScheduleGuard.new(account: Current.account, viewer: current_user, agent_id: organizer_id).call.ok?
  end
end

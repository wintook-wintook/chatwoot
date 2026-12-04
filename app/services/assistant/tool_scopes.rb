# frozen_string_literal: true

# Asistente (Dali) — lo que el usuario puede ver y cambiar, igual que en la pantalla (revisión de permisos
# 2026-12-04): contactos y organizaciones según Clientes, conversaciones de sus bandejas, tareas y citas de casos
# que ve, y tareas sueltas solo con la Agenda. Se incluye en Assistant::Tools.
module Assistant::ToolScopes
  # Como en la pantalla (2026-12-04): sin el área Clientes no ve contactos ni organizaciones; con «solo lo suyo»,
  # las organizaciones a su cargo y las de los contactos que ve (lo mismo que GlobalSearch).
  def contacts
    @grant.allowed?(:clients) ? @grant.contacts(@account.contacts) : @account.contacts.none
  end

  def organizations
    return @account.organizations.none unless @grant.allowed?(:clients)
    return @account.organizations unless @grant.own?(:clients)

    visible = contacts.where.not(organization_id: nil).select(:organization_id)
    @account.organizations.where(owner_id: @grant.user_id).or(@account.organizations.where(id: visible))
  end

  # Lo que se le dice al modelo cuando una función se niega.
  def refusal_text(error)
    error.is_a?(ArgumentError) ? error.message : 'No encontré ese registro o no tienes acceso.'
  end

  def clients_writable!
    raise ArgumentError, 'No tienes permiso para escribir en Clientes.' unless @grant.writable?(:clients)
  end

  # Una tarea o tarea agendada sin caso es de la Agenda: hay que poder escribir ahí (como Tarea rápida).
  def writable_target(args)
    target = target_for(args)
    return target if target&.dig(:ids, 'case_id') || @grant.writable?(:agenda)

    raise ArgumentError, 'No tienes permiso para crear tareas en la Agenda.'
  end

  # Conversaciones, como en la pantalla (2026-12-04): fuera del Administrador, solo las bandejas de las que es miembro; las salas del
  # chat interno ya las cuida InternalChannel::Access.
  def inbox_member?(conversation)
    return true if @grant.admin? || conversation.internal?

    @member_inbox_ids ||= InboxMember.where(user_id: @user.id).pluck(:inbox_id)
    @member_inbox_ids.include?(conversation.inbox_id)
  end

  # 2026-12-04: solo las de casos que ve; las sueltas, las suyas (o todas si ve la Agenda de todos).
  def visible_items(scope, owner)
    return scope if @grant.admin?

    loose = scope.where(case_ticket_id: nil)
    loose = loose.where(owner => @user.id) unless @grant.allowed?(:agenda) && !@grant.own?(:agenda)
    scope.where(case_ticket_id: cases.select(:id)).or(loose)
  end
end

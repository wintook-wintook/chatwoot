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

  # 2026-12-10: Dali daba de alta a alguien que ya estaba (otra forma de escribir su nombre): con el mismo correo o
  # teléfono (últimos 8 dígitos) se usa el que existe.
  def contact_exists!(args)
    same = @account.contacts.where('LOWER(email) = ?', args['email'].to_s.strip.downcase) if args['email'].present?
    phone = args['phone'].to_s.gsub(/\D/, '').last(8)
    same ||= @account.contacts.where("regexp_replace(coalesce(phone_number, ''), '[^0-9]', '', 'g') LIKE ?", "%#{phone}") if phone.length == 8
    found = same&.first
    return unless found

    visible = contacts.exists?(found.id)
    raise ArgumentError, "Ya existe #{client_name(found)} (contact_id #{found.id}) con ese correo o teléfono: úsalo, no lo des de alta." if visible

    raise ArgumentError, 'Ya existe un contacto con ese correo o teléfono, pero no lo tienes a tu cargo: pídeselo a tu supervisor.'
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

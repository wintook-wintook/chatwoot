# frozen_string_literal: true

# Asistente (Dali) — ¿con qué cliente? (revisión de acciones con contacto, 2026-12-10). Toda propuesta que lleva un
# contacto sin caso (cotización, tarea, cita, nota, caso, llamada, seguimiento, cita de un tipo, tarea con el cliente)
# pasa por aquí antes de la tarjeta (Assistant::Tools#proposal): el modelo escogía uno cualquiera o al primero de
# varios con el mismo nombre. También el expediente (client_files y mandar un archivo). Se incluye en Assistant::Tools.
module Assistant::ClientChecks
  GUARDED = %w[create_quote note task meeting create_case whatsapp_call follow_up delegate booking client_task
               add_client_link create_client_doc].freeze

  def client_check!(type, args)
    return unless turn

    new_client_said!(args['name']) if type == 'create_contact'
    return file_client_said!(args['file_id']) if type == 'send_client_file'
    return unless GUARDED.include?(type) && args['contact_id'].present? && args['case_id'].blank?

    client_said!(contacts.find(args['contact_id']))
  end

  # La organización la dijo el usuario (palabras de su nombre), la está viendo, o la trajo search (sus contactos).
  def organization_said!(org)
    return if turn.nil? || organization_known?(org)

    tokens = GlobalSearch.normalize(turn[:said].to_s).split(/[^a-z0-9]+/)
    words = GlobalSearch.normalize(org.name).split(/[^a-z0-9]+/).select { |word| word.length >= 3 }
    return if words.any? { |word| tokens.include?(word) }

    raise ArgumentError, 'El usuario no ha dicho de qué cliente: pregúntaselo (no escojas uno).'
  end

  private

  # El cliente lo dice el usuario (su nombre, apellido, empresa, correo o teléfono en la plática), es el de lo que está
  # viendo o lo eligió de la lista que Dali le dio: si no, el modelo escogía uno cualquiera (el primero de la cuenta).
  # Si lo que dijo («Laura», «Grupo Sureste») les queda a varios, que pregunte cuál (2026-12-10: escogía al primero).
  def client_said!(contact)
    return if turn.nil? || client_known?(contact)

    matched = client_words_said(contact, GlobalSearch.normalize(turn[:said].to_s))
    return unnamed_client!(contact) if matched.empty?

    others = client_namesakes(contact, matched)
    return if others.empty?

    raise ArgumentError, "«#{matched.join(' ')}» les queda a varios contactos (#{([contact] + others).map { |c| client_name(c) }.join(', ')}): " \
                         'pregúntale a cuál (no escojas tú).'
  end

  # Sin duda: es el que está viendo (el contacto, el del caso o la conversación, o el principal de la organización),
  # dijo su correo o teléfono, o lo eligió de la lista que Dali le dio en el turno anterior.
  def client_known?(contact)
    viewing_clients(turn[:context]).include?(contact.id) || client_contact_said?(contact, GlobalSearch.normalize(turn[:said].to_s)) ||
      Array(turn[:clients]).include?(contact.id)
  end

  # Su correo o su teléfono (últimos 8 dígitos) aparece en lo que escribió: es él sin duda.
  def client_contact_said?(contact, said)
    phone = contact.phone_number.to_s.gsub(/\D/, '').last(8)
    (contact.email.present? && said.include?(contact.email.downcase)) || (phone.length == 8 && said.gsub(/\D/, '').include?(phone))
  end

  # Las palabras de su nombre, apellidos u organización que dijo el usuario (palabras completas: «ana» no está en «mañana»).
  def client_words_said(contact, said)
    tokens = said.split(/[^a-z0-9]+/)
    client_name_words(contact).select { |word| tokens.include?(word) }
  end

  def client_name_words(contact)
    text = [contact.name, contact.middle_name, contact.last_name, contact.organization&.name].compact.join(' ')
    GlobalSearch.normalize(text).split(/[^a-z0-9]+/).select { |word| word.length >= 3 }.uniq
  end

  # Otros contactos que el usuario ve con esas mismas palabras. El principal de la organización que nombró no
  # compite con los demás contactos de esa organización.
  def client_namesakes(contact, words)
    scope = words.reduce(contacts.left_joins(:organization).where.not(id: contact.id)) do |found, word|
      found.where("#{client_text_sql} ~ ?", "\\m#{word}\\M")
    end
    org = contact.organization
    scope = scope.where.not(organization_id: org.id) if org && org.primary_contact_id == contact.id && only_org_words?(org, words)
    scope.limit(4).to_a
  end

  def only_org_words?(org, words)
    org_words = GlobalSearch.normalize(org.name).split(/[^a-z0-9]+/)
    words.all? { |word| org_words.include?(word) }
  end

  # Dar de alta: con el nombre que dijo el usuario (2026-12-10: sin cliente, Dali proponía «Cliente no encontrado»).
  def new_client_said!(name)
    tokens = GlobalSearch.normalize(turn[:said].to_s).split(/[^a-z0-9]+/)
    words = GlobalSearch.normalize(name).split(/[^a-z0-9]+/).select { |word| word.length >= 3 }
    return if words.any? { |word| tokens.include?(word) }

    raise ArgumentError, 'El usuario no ha dicho el nombre del cliente nuevo: pregúntale con quién es (no lo inventes).'
  end

  # Mandar un archivo del expediente: a su contacto, con la misma revisión.
  def file_client_said!(file_id)
    file = client_file_scope.visible.find_by(id: file_id)
    contact = file && (file.contact || file.case_ticket&.contact || file.organization&.main_contact)
    client_said!(contact) if contact
  end

  def organization_known?(org)
    seen = clients_now.pluck('id') + Array(turn[:clients])
    viewing = viewing_clients(turn[:context])
    turn[:context].to_h.stringify_keys['organization_id'].to_i == org.id ||
      contacts.exists?(organization_id: org.id, id: seen + viewing)
  end

  # No lo nombró: vale si lo trajo una lectura de este turno («el de las 10» tras buscarlo); si no, que pregunte.
  def unnamed_client!(contact)
    return if client_seen_now?(contact)

    raise ArgumentError, 'El usuario no ha dicho con qué cliente es: pregúntaselo (no escojas uno).'
  end

  # Lo trajo search o get_contact en este turno.
  def client_seen_now?(contact) = clients_now.any? { |row| row['id'] == contact.id }
end

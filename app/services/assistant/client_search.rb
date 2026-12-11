# frozen_string_literal: true

# Asistente (Dali) — encontrar al cliente (contacto) como lo dice el usuario (revisión de cotizar, 2026-12-10).
# La búsqueda de la lupa (GlobalSearch) busca la frase tal cual: «Salinas Roberto», «Pedro Ramírez» (apellido en
# su campo) o «Ana de Ferretería Norte» no salían y Dali ofrecía darlo de alta. Aquí, cuando la frase no trae
# contactos:
#   - por palabras: todas, en cualquier orden, en nombre, apellidos, correo u organización;
#   - por teléfono: con espacios o sin lada (últimos 8 dígitos).
# Y cada organización encontrada trae sus contactos (`main` = su contacto principal): la cotización, la tarea o
# el caso van con una persona, no con la empresa.
#
# viewing_clients: los contactos de lo que está viendo (el contacto, el del caso, el de la conversación o el
# principal de la organización). Se incluye en Assistant::Tools.
module Assistant::ClientSearch
  CLIENT_STOPWORDS = %w[de del la las los el y a al con para por cliente clienta contacto empresa sr sra lic ing].freeze
  CLIENT_LIMIT = 8
  ORG_CONTACTS = 5
  PHONE_DIGITS = 7
  SHORT_LIMIT = 6

  def clients_now = @clients_now ||= []

  # El resultado de `search` con los contactos que la frase no encontró y los de cada organización.
  def with_clients(result, query)
    result[:organizations] = result[:organizations].map { |org| org.merge(contacts: org_contacts(org[:id])) }
    if result[:contacts].empty?
      found = client_fallback(query).to_a
      result[:contacts] = found.map { |contact| contact_ref(contact) }
      result[:totals][:contacts] = found.size if result[:totals]
      result[:organizations] = org_fallback(query) if result[:organizations].empty? && found.empty?
    end
    remember_clients(result)
    result
  end

  # Ids de los contactos de lo que el usuario está viendo (para «cotízale», «agéndale»…).
  def viewing_clients(context)
    context = context.to_h.stringify_keys
    ids = [context['contact_id'], viewing_case_contact(context['case_id']), viewing_conversation_contact(context['conversation_id']),
           viewing_org_contact(context['organization_id'])]
    ids.compact_blank.map(&:to_i).uniq
  end

  # Para el prompt: de quién es lo que está viendo.
  def viewing_note(context)
    context = context.to_h.stringify_keys
    return nil if context.except('page', 'label').blank?

    contact = contacts.find_by(id: viewing_clients(context).first)
    return "Su cliente (contacto) es #{client_name(contact)} (contact_id #{contact.id})." if contact

    context['organization_id'].present? ? org_many_note(context['organization_id']) : nil
  end

  # Los contactos que trajo search en el turno anterior (Assistant::History se los pasa al modelo con su id): si Dali
  # preguntó «¿cuál?», el usuario elige de ahí.
  def self.last_clients(thread)
    Array(thread.messages.reverse.find { |m| m['role'] == 'assistant' }&.dig('clients')).pluck('id')
  end

  private

  # Organización con varios contactos y sin principal: cuáles son (2026-12-10: Dali inventó «Contacto A, B, C»).
  def org_many_note(org_id)
    names = org_contacts(org_id).map { |row| "#{row[:name]} (contact_id #{row[:id]})" }
    "La organización tiene varios contactos: #{names.join(', ').presence || 'ninguno'}. Tarea o visita pueden ir a la " \
      'organización (organization_id); cotización, nota, caso o llamada van con uno de ellos: pregunta con cuál.'
  end

  # Menos de 3 letras (GlobalSearch no busca): por nombre, correo o teléfono.
  def short_search(args)
    q = "%#{ActiveRecord::Base.sanitize_sql_like(args['query'].to_s.strip)}%"
    found = contacts.where('contacts.name ILIKE :q OR contacts.email ILIKE :q OR contacts.phone_number ILIKE :q', q: q).limit(SHORT_LIMIT)
    with_clients({ contacts: found.map { |c| contact_ref(c) },
                   organizations: organizations.where('name ILIKE ?', q).limit(SHORT_LIMIT).map { |o| { id: o.id, name: o.name } },
                   cases: cases.where('case_tickets.folio ILIKE :q OR case_tickets.title ILIKE :q', q: q)
                               .order(updated_at: :desc).limit(SHORT_LIMIT).map { |t| case_ref(t) } }, args['query'])
  end

  def client_fallback(query)
    digits = query.to_s.gsub(/\D/, '')
    return phone_contacts(digits) if digits.length >= PHONE_DIGITS

    words = client_words(query)
    return contacts.none if words.size < 2 # una sola palabra ya la buscó GlobalSearch

    words.reduce(contacts.left_joins(:organization)) { |scope, word| scope.where("#{client_text_sql} LIKE ?", "%#{word}%") }
         .order(updated_at: :desc).limit(CLIENT_LIMIT)
  end

  def org_fallback(query)
    words = client_words(query)
    return [] if words.size < 2

    words.reduce(organizations) { |scope, word| scope.where("#{normalized_sql('organizations.name')} LIKE ?", "%#{word}%") }
         .limit(CLIENT_LIMIT).map { |org| { id: org.id, name: org.name, contacts: org_contacts(org.id) } }
  end

  def phone_contacts(digits)
    tail = digits.last(8)
    contacts.where("regexp_replace(coalesce(contacts.phone_number, ''), '[^0-9]', '', 'g') LIKE ?", "%#{tail}")
            .order(updated_at: :desc).limit(CLIENT_LIMIT)
  end

  # Los contactos de la organización que el usuario ve; primero el principal.
  def org_contacts(org_id)
    org = organizations.find_by(id: org_id)
    return [] unless org

    related = ContactOrganization.where(organization_id: org.id).select(:contact_id)
    scope = contacts.where(organization_id: org.id).or(contacts.where(id: related))
    scope.order(:name).limit(ORG_CONTACTS).map do |contact|
      contact_ref(contact).merge(main: contact.id == org.primary_contact_id || nil).compact
    end
  end

  def remember_clients(result)
    rows = result[:contacts] + result[:organizations].flat_map { |org| Array(org[:contacts]) }
    clients_now.concat(rows.map { |row| { 'id' => row[:id], 'name' => row[:name] } }).uniq!
  end

  def client_words(query)
    GlobalSearch.normalize(query).split(/[^a-z0-9@._+-]+/).reject { |w| w.length < 2 || CLIENT_STOPWORDS.include?(w) }.uniq
  end

  def client_text_sql
    normalized_sql("concat_ws(' ', contacts.name, contacts.middle_name, contacts.last_name, contacts.email, organizations.name)")
  end

  def normalized_sql(expression)
    from, to = GlobalSearch::ACCENTS
    "translate(lower(coalesce(#{expression}, '')), '#{from}', '#{to}')"
  end

  def viewing_case_contact(id) = id.present? ? cases.find_by(id: id)&.contact_id : nil

  def viewing_conversation_contact(number)
    number.present? ? @account.conversations.find_by(display_id: number)&.contact_id : nil
  end

  # La organización: su contacto principal o, si solo tiene uno, ese (con varios, que diga cuál).
  def viewing_org_contact(id)
    org = id.present? ? organizations.find_by(id: id) : nil
    return nil unless org
    return org.primary_contact_id if org.primary_contact&.organization_id == org.id

    ids = contacts.where(organization_id: org.id).limit(2).pluck(:id)
    ids.one? ? ids.first : nil
  end
end

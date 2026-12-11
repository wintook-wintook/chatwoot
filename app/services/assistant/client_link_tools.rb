# frozen_string_literal: true

# Asistente (Dali) — «agrega esta liga al expediente de…» (2026-12-11): propose_add_client_link deja la tarjeta y al
# confirmar Assistant::ClientFileRunner#run_add_client_link la guarda (ClientFiles::Link). «Créale un documento / una hoja
# de cálculo a…»: propose_create_client_doc crea el Google Doc, Sheet o Slides vacío en la carpeta del cliente o del caso
# en el Drive de la empresa (run_create_client_doc). Se incluye en Assistant::Tools.
module Assistant::ClientLinkTools
  def prepare_add_client_link(args)
    target = client_link_target(args)
    url = args['url'].to_s.strip
    raise ArgumentError, 'Falta la liga (debe empezar con http:// o https://).' unless url.match?(%r{\Ahttps?://\S+\z}i)

    category = client_link_category(args['category'])
    name = args['name'].to_s.strip.first(255).presence
    [client_link_payload(target, url, name, category),
     { 'rows' => [['NAME', name || url.truncate(80)], ['CLIENT', client_link_owner(target)], ['TYPE', category&.name]].select(&:last) }]
  end

  def prepare_create_client_doc(args)
    raise ArgumentError, I18n.t('client_files.errors.drive_needed') unless @account.drive_connection

    kind = args['kind'].to_s
    raise ArgumentError, I18n.t('client_files.errors.bad_kind') unless GoogleDrive::Client::NATIVE.key?(kind)

    target = client_link_target(args)
    category = client_link_category(args['category'])
    name = args['name'].to_s.strip.first(255).presence || I18n.t("client_files.new_names.#{kind}")
    payload = client_link_payload(target, nil, name, category).merge('kind' => kind)
    [payload, { 'rows' => [['NAME', name], ['DOC_KIND', I18n.t("client_files.kinds.#{kind}")], ['CLIENT', client_link_owner(target)],
                           ['TYPE', category&.name]].select(&:last) }]
  end

  # El caso, contacto u organización de la liga (que el usuario ve y en el que puede escribir).
  def client_link_target(args)
    return { case_ticket: client_link_case(args['case_id']) } if args['case_id'].present?
    raise ArgumentError, 'No tienes permiso para escribir en Clientes.' unless @grant.writable?(:clients)
    return { contact: said_contact(args['contact_id']) } if args['contact_id'].present?
    return { organization: said_organization(args['organization_id']) } if args['organization_id'].present?

    raise ArgumentError, 'Dime de qué cliente (búscalo con search y pasa contact_id, organization_id o case_id).'
  end

  private

  def client_link_payload(target, url, name, category)
    { 'url' => url, 'name' => name, 'category_id' => category&.id, 'case_id' => target[:case_ticket]&.id,
      'contact_id' => target[:contact]&.id, 'organization_id' => target[:organization]&.id }.compact
  end

  def client_link_case(id)
    ticket = cases.find(id)
    raise ArgumentError, 'No puedes escribir en ese caso.' unless @grant.case_writable?(ticket)

    ticket
  end

  def client_link_category(name)
    name.present? ? @account.crm_lookups.file_category.find_by('name ILIKE ?', name.to_s.strip) : nil
  end

  def client_link_owner(target)
    ticket = target[:case_ticket]
    return "#{ticket.folio} #{ticket.title}" if ticket
    return client_name(target[:contact]) if target[:contact]

    target[:organization]&.name
  end
end

# Soporte eficiente · F8, Portal del cliente (/cliente/:token): «mi cliente no puede entrar», «la liga no abre», «no ve sus
# cotizaciones o documentos». Se entra con una liga, sin usuario ni contraseña. No crea ni renueva ligas, y nunca trae la liga:
#   …call(customer: 'Acme', about: 'no ve sus cotizaciones')
class Support::Checks::Rules::ClientPortal < Support::Checks::Rules::Base
  MODULE_KEY = 'client_portal'.freeze
  SETTINGS = 'Ajustes › Portales › Portal del cliente'.freeze

  def call(customer: nil, about: nil)
    raise ArgumentError, 'Tu rol no entra a Clientes: pídeselo al Administrador.' unless @grant.allowed?(:clients)

    @about = about.to_s
    return report('El portal del cliente', overview) if customer.blank?

    @owner = find_owner(customer)
    @link = active_link
    report("El portal de «#{@owner.name}»", @link ? [link_findings, content_findings] : [no_link])
  end

  private

  def links = @account.client_portal_links
  def where = "Clientes › «#{@owner.name}» › Portal del cliente"
  def settings = @settings ||= CaseSetting.for_account(@account)
  def organization? = @owner.is_a?(Organization)

  # Primero el nombre completo; la organización antes que el contacto.
  def find_owner(name)
    text = name.to_s.squish
    exact = [visible_organizations, visible_contacts].lazy.filter_map { |scope| scope.find_by('LOWER(name) = ?', text.downcase) }.first
    exact || visible_contacts.from_email(text) ||
      [visible_organizations, visible_contacts].lazy.filter_map { |scope| scope.where('name ILIKE ?', like(text)).order(:id).first }.first ||
      raise(ArgumentError, "No encontré al cliente «#{text}» entre los que ves.")
  end

  def owner_links = organization? ? links.where(organization_id: @owner.id) : links.where(contact_id: @owner.id)

  # El suyo o, si es un contacto, el de su organización.
  def active_link
    owner_links.active.last || (links.active.find_by(organization_id: @owner.organization_id) if !organization? && @owner.organization_id)
  end

  def overview
    count = links.active.count
    return [finding('none', 'warn', 'Ningún cliente tiene su portal creado', action: 'Créalo desde el cliente y mándale su enlace.')] if count.zero?

    [finding('overview', 'ok', "#{count} clientes tienen su portal activo; #{links.active.where(last_used_at: nil).count} no lo han abierto",
             detail: 'Se entra con su enlace, sin usuario ni contraseña.', action: 'Dime qué cliente es y lo reviso a fondo.')]
  end

  # ---- el enlace ----
  def no_link
    old = owner_links.exists?
    finding(old ? 'link_off' : 'no_link', 'fail', old ? 'Su portal está desactivado: el enlace que tiene ya no abre' : 'Todavía no tiene portal',
            detail: 'Se entra con un enlace propio, sin usuario ni contraseña.', action: 'Dale «Crear enlace», cópialo y mándaselo.', where: where)
  end

  def link_findings
    [renewed_finding, used_finding, person_finding]
  end

  # Al renovar, el anterior deja de servir: quien guardó el viejo ve que no abre.
  def renewed_finding
    old = links.where(active: false, organization_id: @link.organization_id, contact_id: @link.contact_id).where('id < ?', @link.id)
    return unless old.exists?

    unused = @link.last_used_at.nil?
    finding('renewed', unused ? 'fail' : 'warn', "Su enlace se cambió el #{at(@link.created_at)}: el anterior ya no abre",
            detail: ('El nuevo todavía nadie lo ha abierto: seguramente tiene guardado el viejo.' if unused),
            action: 'Copia el enlace actual y mándaselo.', where: where)
  end

  def used_finding
    return finding('used', 'ok', "Su enlace funciona; lo abrieron por última vez el #{at(@link.last_used_at)}") if @link.last_used_at

    finding('never_used', 'warn', 'Su enlace está activo, pero nadie lo ha abierto',
            detail: 'No necesita usuario ni contraseña, solo el enlace completo.',
            action: 'Cópialo y vuelve a mandárselo.', where: where)
  end

  def person_finding
    return if @link.organization_id.nil? || @link.people.exists?

    finding('no_people', 'warn', 'La organización no tiene contactos: nadie puede firmar lo que hace en su portal',
            action: 'Agrégale al menos un contacto.', where: "Clientes › «#{@owner.name}»")
  end

  # ---- lo que ve ----
  def content_findings
    [cases_finding, (quotes_finding if @about.match?(/cotiza/i)), (requests_finding if @about.match?(/solicitud|abrir|levantar|reportar/i)),
     (documents_findings if @about.match?(/document|archivo|subir/i))]
  end

  def snapshot = @snapshot ||= ::ClientPortal::Snapshot.new(@link)

  def cases_finding
    count = snapshot.cases.size
    finding('cases', 'ok', count.zero? ? 'En su portal no hay casos que mostrar' : "En su portal ve #{count} casos",
            detail: 'Ve los abiertos y los cerrados en los últimos 30 días; las oportunidades de venta nunca.')
  end

  def quotes_finding
    unless settings.client_portal_on?(:quotes)
      return off('quotes', 'Las cotizaciones no se muestran en el portal: está apagado',
                 '«Sus cotizaciones»')
    end

    count = snapshot.quotes.size
    drafts = Quote.where(account_id: @account.id, contact_id: @link.people.select(:id)).draft.count
    finding('quotes', count.zero? ? 'warn' : 'ok', "En su portal ve #{count} cotizaciones",
            detail: ['Salen las enviadas o pospuestas y las de los últimos 30 días.', ("Tiene #{drafts} en borrador, que no ve." if drafts.positive?)]
                      .compact.join(' '), action: ('Mándale la cotización: en borrador no aparece.' if count.zero? && drafts.positive?))
  end

  def requests_finding
    unless settings.client_portal_on?(:requests)
      return off('requests', 'No puede abrir solicitudes desde su portal: está apagado',
                 '«Abrir solicitudes nuevas»')
    end
    return if snapshot.request_types.any?

    finding('no_public_types', 'fail', 'No puede abrir solicitudes: ningún tipo de caso es público', action: 'Marca al menos un tipo como público.',
                                                                                                     where: 'Ajustes › Tipos de caso')
  end

  def off(key, title, option) = finding("#{key}_off", 'fail', title, action: "Que un Administrador prenda #{option}.", where: SETTINGS)

  def documents_findings
    files = ClientFiles::Scope.new(@account, @grant)
    files = organization? ? files.for_organization(@owner) : files.for_contact(@owner)
    hidden = files.where(direction: 'team', visible_to_client: false).count
    [Support::Checks::Rules::Drive.new(account: @account, user: @user, grant: @grant, zone: @zone).connection_findings,
     finding('documents', hidden.positive? ? 'warn' : 'ok', "En «Mis documentos» ve #{ClientFiles::Portal.for(@link).size} archivos",
             detail: ("Hay #{hidden} que subió tu equipo y no están compartidos con el cliente." if hidden.positive?),
             action: ('Marca «Visible al cliente» en los que deba ver.' if hidden.positive?), where: "Clientes › «#{@owner.name}» › Archivos")]
  end
end

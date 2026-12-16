# CrmZeus E2 — manda una organización como cliente a Kontrolya CRM Administrativo (CRMZeus, v2/org/upd_Organizacion) y
# guarda la liga (CLIENTE_ID, CLAVE_CLIENTE_ID, DIR_CLI_ID) y la clave final. Sin liga da de alta; con liga actualiza.
# Si CRMZeus rechaza, levanta Crmzeus::Client::Error con su mensaje y no toca la liga.
#
#   Crmzeus::CustomerSync.enabled?(account)        # hay integración crmzeus activa
#   Crmzeus::CustomerSync.new(organization).push!   # => notas de catálogos sin coincidencia
#   Crmzeus::CustomerSync.on_convert(organization)  # => { crmzeus_id:, crmzeus_notes: } para el evento, o nil
class Crmzeus::CustomerSync
  def self.enabled?(account)
    account.hooks.exists?(app_id: 'crmzeus', status: 'enabled')
  end

  # «Convertir a cliente»: con la integración activa, primero el alta en CRMZeus; si la rechaza levanta
  # Crmzeus::Client::Error y no se convierte. Regresa lo que va en el evento de la etapa (o nil).
  def self.on_convert(organization)
    return unless organization.prospect? && enabled?(organization.account)

    notes = new(organization).push!
    { crmzeus_id: organization.crmzeus_id, crmzeus_notes: notes.presence }.compact
  end

  def initialize(organization, client: nil)
    @organization = organization
    @client = client || Crmzeus::Client.for_account(organization.account)
  end

  def push!
    matcher = Crmzeus::CatalogMatcher.new(@client)
    result = @client.upsert_organization(Crmzeus::CustomerPayload.new(@organization, matcher).body)
    save_link(crmzeus_id: result['CLIENTE_ID'].to_i, crmzeus_key_id: result['CLAVE_CLIENTE_ID'].presence&.to_i,
              crmzeus_address_id: result['DIR_CLI_ID'].presence&.to_i, crmzeus_synced_at: Time.current, crmzeus_error: nil)
    adopt_key(result['CLAVE'], matcher.notes)
    matcher.notes
  end

  private

  # La clave final es la de CRMZeus (consecutivo o mascarilla; Microsip la rellena con espacios a la izquierda).
  def adopt_key(clave, notes)
    clave = clave.to_s.strip
    return if clave.blank? || clave == @organization.key
    if Organization.where(account_id: @organization.account_id).where.not(id: @organization.id).exists?(['lower(key) = ?', clave.downcase])
      return notes << "CRMZeus le asignó la clave «#{clave}», pero otra organización de Wintook ya la usa"
    end

    save_link(key: clave)
  end

  # Sin validaciones ni callbacks: la liga se guarda aunque la organización tenga otros datos pendientes.
  def save_link(attributes)
    @organization.update_columns(attributes) # rubocop:disable Rails/SkipsModelValidations
  end
end

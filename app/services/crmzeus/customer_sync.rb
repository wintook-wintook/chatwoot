# CrmZeus E2 — manda una organización a Kontrolya CRM Administrativo (CRMZeus, v2/org/upd_Organizacion) y guarda la liga
# (CLIENTE_ID, CLAVE_CLIENTE_ID, DIR_CLI_ID) y la clave final. Sin liga da de alta; con liga actualiza. Si CRMZeus rechaza,
# levanta Crmzeus::Client::Error con su mensaje y no toca la liga.
# Prospectos (2026-12-19): el prospecto también se manda (como prospecto, TIPO_ORG 2); al convertirlo, si ya estaba ligado,
# CRMZeus lo pasa a cliente con el mismo CLIENTE_ID (Crmzeus::CustomerPayload#convert?).
# Ya existía allá (2026-12-19): un alta que CRMZeus encuentra (RFC no genérico, nombre comercial, razón social o clave)
# regresa 409 con su CLIENTE_ID y TIPO_ORG; se liga y se reenvía una sola vez:
#   - prospecto allá: se actualiza como prospecto o, si aquí es (o pasa a) cliente, se convierte allá con CONVERT;
#   - cliente allá: se actualiza como cliente; un prospecto de Wintook no se liga a un cliente (error: convertirlo aquí);
#   - ese CLIENTE_ID ya ligado a otra organización de Wintook: error, sin ligar.
#
#   Crmzeus::CustomerSync.enabled?(account)                         # hay integración crmzeus activa
#   Crmzeus::CustomerSync.new(organization).push!                    # => notas de catálogos sin coincidencia
#   Crmzeus::CustomerSync.new(organization, target: :customer).push! # «Convertir a cliente»
#   Crmzeus::CustomerSync.on_convert(organization)                   # => { crmzeus_id:, crmzeus_notes: } para el evento, o nil
#   Crmzeus::CustomerSync.on_save(organization)                      # => notas, o nil si no hay integración
class Crmzeus::CustomerSync
  # Alta de cliente o conversión sin calle o sin ciudad (o con una ciudad que CRMZeus no tiene): no se manda. CRMZeus las exige
  # en su pantalla pero su API no las valida y con SAE truena con un error de SQL (2026-12-17). El prospecto no las exige.
  # Hereda de Client::Error para que los rescates actuales lo atrapen.
  class MissingAddress < Crmzeus::Client::Error
    # No es un rechazo de CRMZeus: «<key>_not_sent» si existe (p. ej. crmzeus_save_not_sent), si no el mensaje tal cual.
    def user_message(key)
      I18n.t("#{key}_not_sent", message: message, default: message)
    end
  end

  def self.enabled?(account)
    account.hooks.exists?(app_id: 'crmzeus', status: 'enabled')
  end

  # «Convertir a cliente»: con la integración activa, primero el alta (o la conversión del prospecto ligado) en CRMZeus; si
  # la rechaza levanta Crmzeus::Client::Error y no se convierte. Regresa lo que va en el evento de la etapa (o nil).
  def self.on_convert(organization)
    return unless organization.prospect? && enabled?(organization.account)

    notes = new(organization, target: :customer).push!
    { crmzeus_id: organization.crmzeus_id, crmzeus_notes: notes.presence }.compact
  end

  # E3 — al guardar un cliente o un prospecto (ligado o no) con la integración activa: alta o actualización en CRMZeus, como
  # lo que es. Lo de Wintook ya quedó guardado: si CRMZeus rechaza, queda crmzeus_error (para «Reintentar») y levanta
  # Crmzeus::Client::Error.
  def self.on_save(organization)
    return unless enabled?(organization.account)

    new(organization).push!
  rescue Crmzeus::Client::Error => e
    organization.update_columns(crmzeus_error: e.message) # rubocop:disable Rails/SkipsModelValidations
    raise
  end

  # target: :customer o :prospect (por omisión, la etapa de la organización).
  def initialize(organization, client: nil, target: nil)
    @organization = organization
    @client = client || Crmzeus::Client.for_account(organization.account)
    @target = target
  end

  def push!
    @matcher = Crmzeus::CatalogMatcher.new(@client)
    @notes = []
    result = send_payload
    save_link(crmzeus_id: result['CLIENTE_ID'].to_i, crmzeus_key_id: result['CLAVE_CLIENTE_ID'].presence&.to_i,
              crmzeus_address_id: result['DIR_CLI_ID'].presence&.to_i, crmzeus_synced_at: Time.current, crmzeus_error: nil)
    adopt_key(result['CLAVE'], @notes)
    (@notes + @matcher.notes).uniq
  end

  private

  # linked_as: en el reenvío después del 409, lo que es allá el registro que ya existía.
  def send_payload(linked_as: nil)
    payload = Crmzeus::CustomerPayload.new(@organization, @matcher, target: @target, linked_as: linked_as)
    check_address!(payload) if payload.becomes_customer?
    @client.upsert_organization(payload.body)
  rescue Crmzeus::Client::Exists => e
    raise if linked_as

    link_existing!(e)
    retry_linked(e)
  end

  # La liga solo se guarda si el reenvío pasa (save_link en push!).
  def retry_linked(exists)
    send_payload(linked_as: exists.prospect? ? :prospect : :customer)
  rescue Crmzeus::Client::Error
    @organization.crmzeus_id = nil
    @notes.clear
    raise
  end

  def link_existing!(exists)
    check_linkable!(exists)
    @organization.crmzeus_id = exists.crmzeus_id
    type = I18n.t("organizations.errors.crmzeus_exists_#{exists.prospect? ? 'prospect' : 'client'}_word")
    @notes << I18n.t('organizations.errors.crmzeus_exists_note', type: type, id: exists.crmzeus_id)
  end

  def check_linkable!(exists)
    id = exists.crmzeus_id
    other = @organization.account.organizations.where.not(id: @organization.id).find_by(crmzeus_id: id)
    raise Crmzeus::Client::Error, I18n.t('organizations.errors.crmzeus_exists_linked', id: id, name: other.name) if other
    return if exists.prospect? || (@target || @organization.stage).to_sym != :prospect

    raise Crmzeus::Client::Error, I18n.t('organizations.errors.crmzeus_exists_customer', id: id)
  end

  def check_address!(payload)
    missing = missing_address(payload.body, payload.primary_address)
    return if missing.empty?

    # Conector propio: es.yml no tiene support.array y to_sentence caería en el «and» de inglés.
    and_word = I18n.t('organizations.errors.crmzeus_and')
    missing = missing.to_sentence(two_words_connector: and_word, last_word_connector: and_word)
    raise MissingAddress, I18n.t('organizations.errors.crmzeus_address', missing: missing)
  end

  def missing_address(body, address)
    missing = []
    missing << I18n.t('organizations.errors.crmzeus_missing_street') if body['NOMBRE_CALLE'].blank?
    if address&.city.nil?
      missing << I18n.t('organizations.errors.crmzeus_missing_city')
    elsif body['CIUDAD_ID'].blank?
      missing << I18n.t('organizations.errors.crmzeus_unknown_city', city: address.city.name)
    end
    missing
  end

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

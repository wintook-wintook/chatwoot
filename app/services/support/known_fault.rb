# Fallas conocidas · K1 (docs/dali_fallas_conocidas_plan.md): ¿esta falla nuestra ya tiene su caso, y en qué va?
#   Support::KnownFault.find(key: 'system.server_error.contacts.show', signature: '…') → KnownFault o nil
#     .ticket   el caso «Falla nuestra» (cuenta de Kontrolya)
#     .state    registered (nadie la ha confirmado) · confirmed · returned (se corrigió y volvió)
#               fixed (se avisó que ya quedó, esté o no cerrado el caso; hasta FIXED_FOR)
#     .again    la misma, sabiendo que volvió a salir: ya no cuenta como corregida
#     .workaround   qué hacer mientras, si una persona del equipo lo escribió al confirmarla
#   Support::KnownFault.open_ticket(key:, signature:) → solo el caso abierto, para sumarle a quién le pasa
#     .confirm!(workaround:, by:)   una persona del equipo la confirma desde la ficha del caso (K5); vacío, sin «mientras»
# Solo lo comprobado: el código de la revisión o la firma del error (Support::FaultSignature). Nunca se compara lo que escribió el cliente.
class Support::KnownFault
  META = Support::SystemFault::META
  FIXED_FOR = 30.days # D7
  CODE = 'code.'.freeze
  WORKAROUND_MAX = 500
  Error = Class.new(StandardError)

  attr_reader :ticket

  class << self
    def find(key: nil, signature: nil)
      ticket = open_ticket(key: key, signature: signature) || fixed_ticket(key: key, signature: signature)
      ticket && new(ticket)
    end

    def open_ticket(key: nil, signature: nil)
      matching(key, signature).where.not(status: CaseTicket::CLOSED_STATUSES).order(:id).last
    end

    # Lo que se guarda en el caso, sin repetir la firma.
    def signed(fault, signature)
      signature ? fault.merge('signatures' => fault['signatures'].to_a | [signature]) : fault
    end

    private

    def fixed_ticket(key:, signature:)
      matching(key, signature).where("(metadata -> '#{META}' ->> 'fixed_at')::timestamptz > ?", FIXED_FOR.ago).order(:id).last
    end

    def matching(key, signature)
      account = Support::Escalation.portal&.account
      return CaseTicket.none if account.nil? || [key, signature].none?(&:present?)

      tickets = account.case_tickets
      by_key = with_key(tickets, key, signature)
      signature.present? ? by_key.or(tickets.where("jsonb_exists(metadata -> '#{META}' -> 'signatures', ?)", signature)) : by_key
    end

    # Una línea se mueve: si hay firma, la línea solo cuenta en los casos de antes, que no la guardaban.
    def with_key(tickets, key, signature)
      return tickets.none if key.blank?

      found = tickets.where("? IN (metadata -> '#{META}' ->> 'key', metadata -> '#{META}' ->> 'code_key')", key)
      key.start_with?(CODE) && signature.present? ? found.where("metadata -> '#{META}' -> 'signatures' IS NULL") : found
    end
  end

  def initialize(ticket, again: false)
    @ticket = ticket
    @again = again
  end

  def again = self.class.new(@ticket, again: true)
  def again? = @again

  def state
    return 'fixed' if !@again && fixed_at && fixed_at > FIXED_FOR.ago

    return 'returned' if @again || fault['returned_at'].present?

    confirmed? ? 'confirmed' : 'registered'
  end

  def fixed? = state == 'fixed'
  def confirmed? = fault['confirmed_at'].present?
  def fixed_at = fault['fixed_at'].presence&.to_time
  def fixed_version = fault['fixed_version'].presence
  def workaround = (fault['workaround'].presence if confirmed? && !fixed?)

  # Deja una nota con quién y qué cambió. Dar clic otra vez sin cambiar nada no repite la nota.
  def confirm!(workaround:, by:)
    text = workaround.to_s.strip
    raise Error, t(:workaround) if text.length > WORKAROUND_MAX

    @ticket.with_lock do
      raise Error, t(:already_fixed) if fixed?
      next if confirmed? && fault['workaround'].to_s == text

      save_confirmation(text)
      Support::Escalation.in_portal_locale { @ticket.add_internal_note!(content: confirmed_note(text), actor: by) }
    end
  end

  private

  def t(key, **) = I18n.t("support.known_fault.#{key}", **)

  def save_confirmation(text)
    confirmed = fault.merge('confirmed_at' => fault['confirmed_at'] || Time.current.iso8601, 'workaround' => text)
    @ticket.update!(metadata: @ticket.metadata.merge(META => confirmed))
  end

  def confirmed_note(text) = text.empty? ? t(:confirmed) : t(:confirmed_with, text: text)
  def fault = @ticket.metadata.to_h.fetch(META, {})
end

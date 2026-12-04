# frozen_string_literal: true

# ================================================================================
# proyecto@solicitudes — EL CONTACTO EN SITIO Y EL EQUIPO PEDIDO (03/12/2026, conv. 72 de SSUSA)
# ================================================================================
# Lo usa Registry (salió de ahí para no crecerlo):
#   · @solicitudes(contacto=mismo): un servicio nuevo sin contacto toma el de otro servicio abierto
#   · el contacto que quedó solo en el campo del caso pasa también al servicio (y a la descripción)
#   · un caso que apartó una unidad de otro tipo (Choice#take_unit_kind) se sigue reconociendo por
#     el equipo que pidió, y nombrarlo así no le regresa ese equipo
# ================================================================================
module ContactTrackings::ServiceRequests::SharedContact
  # Título y descripción con lo que ya tiene el caso (Choice, al apartar una unidad de otro tipo).
  def refresh!(ticket)
    datos = ticket.metadata[ContactTrackings::ServiceRequests::Registry::META_KEY].to_h
    ticket.update!(title: title(datos), description: description(datos))
  end

  private

  # Los campos particulares del tipo de caso (Fields) y sus claves.
  def fields_for(ticket)
    ContactTrackings::ServiceRequests::Fields.new(account: @message.account, case_type_id: ticket.case_type_id,
                                                  skip: ticket.metadata[ContactTrackings::ServiceRequests::Fields::ASSIGNED_KEY],
                                                  unknown_pending: options.unknown_pending?)
  end

  def field_keys(ticket)
    ticket.case_type&.case_type_fields&.map(&:key) || []
  end

  # El último dato gana (sin borrar lo que no vino); si dio otro contacto, ya no es «el mismo del caso…».
  def merged_service(anterior, datos)
    combinado = merged_dates(anterior.merge(datos.reject { |_, valor| valor.blank? }), datos)
    return combinado if datos['site_contact'].blank? || same_contact?(datos['site_contact'], anterior['site_contact'])

    combinado.except('contacto_de')
  end

  # @solicitudes(contacto=mismo) (03/12/2026, conv. 72): el cliente dio «Benjamin 938…» para el
  # servicio 1 y, 10 minutos después, el 2 se lo volvió a pedir. Sin contacto propio, el servicio
  # nuevo toma el del último servicio abierto que lo tenga; el bloque lo dice para que lo cambie.
  def with_shared_contact(datos)
    return datos if datos['site_contact'].present?

    origen = self.class.open_cases(@conversation).to_a.reverse.find { |caso| shared_contact(caso).present? }
    origen ? datos.merge('site_contact' => shared_contact(origen), 'contacto_de' => origen.folio.presence || origen.id.to_s) : datos
  end

  # El del servicio o, si solo quedó en el campo del caso, el campo «contacto…».
  def shared_contact(caso)
    caso.metadata.dig(ContactTrackings::ServiceRequests::Registry::META_KEY, 'site_contact').presence || contact_field_value(caso)
  end

  def contact_field_value(caso)
    clave = field_keys(caso).find { |k| fold(k).include?('contacto') }
    clave && caso.custom_attributes.to_h[clave].presence
  end

  # «Benjamin 9381047968» y «Benjamin, 938 104 7968» son el mismo: mismo teléfono, o mismo texto.
  def same_contact?(uno, otro)
    return false if uno.blank? || otro.blank?

    numeros = [uno, otro].map { |texto| texto.to_s.gsub(/\D/, '') }
    numeros.first.size >= 7 ? numeros.first == numeros.last : fold(uno) == fold(otro)
  end

  # 03/12/2026 (conv. 72): «9381047958 benjakin» llenó el campo «Contacto en sitio» del caso, pero el
  # servicio seguía sin responsable (y la descripción, sin él). El campo lo pasa al servicio.
  def contact_to_service(ticket)
    datos = ticket.metadata[ContactTrackings::ServiceRequests::Registry::META_KEY].to_h
    valor = contact_field_value(ticket)
    return if valor.blank? || valor == ContactTrackings::ServiceRequests::Fields::PENDING_VALUE || same_contact?(datos['site_contact'], valor)
    # Uno que dio el cliente no se toca; el que se tomó de otro servicio (contacto=mismo), sí.
    return if datos['site_contact'].present? && datos['contacto_de'].blank?

    datos = datos.except('contacto_de').merge('site_contact' => valor)
    ticket.update!(metadata: ticket.metadata.merge(ContactTrackings::ServiceRequests::Registry::META_KEY => datos), description: description(datos))
  end

  # Con una unidad de otro tipo ya apartada (Choice#take_unit_kind), el caso también es «el del
  # tortón» que pidió: «el tortón de Carmen» lo sigue encontrando.
  def keys_of(anterior)
    pedido = anterior['equipo_pedido'].presence
    [key(anterior), (key(anterior.merge('equipment_type' => pedido, 'label' => pedido)) if pedido)].compact
  end

  # Y nombrarlo así no le regresa el equipo pedido: el caso ya tiene su unidad.
  def without_requested_kind(anterior, datos)
    pedido = anterior['equipo_pedido'].presence
    return datos if pedido.nil? || fold(datos['equipment_type']) != fold(pedido)

    datos.except('equipment_type', 'label')
  end
end

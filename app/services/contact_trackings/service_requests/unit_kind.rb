# frozen_string_literal: true

# ================================================================================
# proyecto@solicitudes — AL APARTAR OTRA UNIDAD, EL CASO TOMA SU TIPO (03/12/2026, conv. 72 de SSUSA)
# ================================================================================
# Lo usa Choice#hold. Pidió un tortón, no había y apartó la plana TP-49 de «lo más parecido»: el caso
# seguía diciendo «Equipo: torton» con la unidad TP-49. Ahora el equipo del caso pasa a ser el de la
# unidad apartada y lo que pidió queda como «Equipo pedido» (Registry lo sigue reconociendo por él).
# ================================================================================
module ContactTrackings::ServiceRequests::UnitKind
  private

  def take_unit_kind(caso, oferta)
    datos = caso.metadata['servicio'].to_h
    tipo = oferta['unidad'].to_s.split(' · ').first.to_s.strip
    return unless other_kind?(tipo, datos['equipment_type'])

    caso.update!(metadata: caso.metadata.merge('servicio' => datos.merge(kind_change(datos, tipo))))
    registro.refresh!(caso)
  end

  # «Plataforma plana» para «plana» es el mismo; para «torton», otro.
  def other_kind?(tipo, pedido)
    return false if tipo.blank? || pedido.blank?

    fold(tipo).delete(' ').exclude?(fold(pedido).delete(' '))
  end

  def kind_change(datos, tipo)
    pedido = datos['equipment_type'].to_s.strip
    nuevos = { 'equipment_type' => tipo, 'equipo_pedido' => datos['equipo_pedido'].presence || pedido }
    fold(datos['label']) == fold(pedido) ? nuevos.merge('label' => tipo) : nuevos
  end

  def fold(texto)
    I18n.transliterate(texto.to_s).downcase.strip
  end
end

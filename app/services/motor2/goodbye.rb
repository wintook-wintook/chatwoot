# frozen_string_literal: true

# Motor 2.0 — ¿el mensaje del cliente SOLO se despide o agradece? («Gracias, es todo», «ok, muchas gracias, hasta luego»).
# Se quita lo que es despedida y cortesía: si queda algo («gracias, ¿y el horario?», «no me interesa, gracias», «sí, por
# favor»), no es despedida y lo contesta el agente. Lo usa Motor2::FixedReplies.
module Motor2::Goodbye
  CORE = /\b(muchas\s+|mil\s+)?gra(c|s)ias\b|\bagradezco\b|\b(eso\s+)?(es|seria|era)\s+todo\b|\bnada\s+mas\b|\badios\b|\bbye\b|\bnos\s+vemos\b|
          \bhasta\s+(luego|pronto|manana|la\s+proxima)\b|\b(luego|despues|mas\s+tarde)\s+(le|te|les)\s+(escribo|hablo|marco|aviso|contacto)\b|
          \bque\s+(tenga|tengas|pase|pases|este|estes)\s+(un\s+|una\s+)?(muy\s+)?(buena?|bonit[oa]|excelente|lindo|bien)
          (\s+(dia|tarde|noche|fin\s+de\s+semana))?\b/x
  EXTRA = /\b(ok(ey|ay)?|a+h+|oh|orale|sale|super|genial|claro|esta\s+bien|vale|va|
           muy\s+amables?|muy\s+bien|perfecto|excelente|listo|entendido|de\s+acuerdo|enterad[oa]|no|
           por\s+ahora|por\s+el\s+momento|
           por\s+(toda\s+)?(la|su|tu)\s+(informacion|atencion|ayuda|apoyo|tiempo|info)|por\s+todo|igualmente|saludos|senorita|senor|licenciad[oa]|
           buen(as|os)?\s+(dia|dias|tarde|tardes|noche|noches)|le|te|les|muchas|entonces|bueno|y|pues|ya|con\s+eso)\b/x

  module_function

  def said?(text)
    return false if text.to_s.match?(/[¿?]/)

    plain = I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]+/, ' ').squish
    plain.match?(CORE) && plain.gsub(CORE, ' ').gsub(EXTRA, ' ').strip.empty?
  end
end

# Soporte: configuración o código · G4 (D6, D7): lo que se le contestaría al cliente. Va en la nota interna: una persona lo revisa y lo manda.
# Nunca lleva archivos, líneas ni nombres internos, ni discute de quién es la culpa. Si es nuestro o no se sabe, el texto es fijo.
class Support::Investigator::Draft
  FIXED = %w[codigo sin_confirmar].freeze
  INTERNAL = %r{\w\.(?:rb|vue|js|yml)\b|\b(?:app|lib|config)/|::|
                \b(?:error|falla|problema)\s+(?:de|en)l?\s+(?:el\s+|la\s+)?(?:c[oó]digo|configuraci[oó]n)}ix

  def initialize(verdict, written)
    @verdict = verdict
    @written = written.to_s.strip
  end

  # nil: no hay borrador que se pueda usar.
  def text
    return I18n.t("support.investigator.draft.#{@verdict}") if FIXED.include?(@verdict)

    @written if @written.present? && !@written.match?(INTERNAL)
  end
end

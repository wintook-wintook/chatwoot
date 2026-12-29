# Agente de soporte (docs/agente_soporte_plan.md F0). Un hallazgo de una revisión: lo que el modelo cuenta al usuario,
# sin inventar. `code` es estable (p. ej. channel.email.reauthorization_required): con él se arma la firma del problema
# y se encuentran soluciones de otros (§7).
#   status  ok | warn | fail | unknown   (unknown = no se pudo revisar; nunca truena la revisión)
class Support::Finding
  STATUSES = %w[ok warn fail unknown].freeze
  PROBLEMS = %w[warn fail].freeze
  CODE_FORMAT = /\A[a-z0-9_]+(\.[a-z0-9_]+)+\z/

  attr_reader :code, :status, :title, :detail, :action, :where, :fix, :signature

  def self.from_h(hash)
    hash = hash.to_h.symbolize_keys
    new(**hash.slice(:code, :status, :title, :detail, :action, :where))
  end

  TEXTS = %i[detail action where].freeze

  # texts: detail (por qué), action (qué hacer), where (dónde se hace).
  # fix (F19, §10.2): el arreglo que el botón «Arreglar» puede hacer: { 'key' => clave de Support::Fixes, 'params' => {} }.
  # Lo pone la revisión (código), nunca el modelo; no va en to_h (el modelo no lo ve).
  # signature (fallas conocidas, K2): la de un error nuestro (Support::FaultSignature). Tampoco va en to_h: nombra el archivo.
  def initialize(code:, status:, title:, fix: nil, **texts)
    @signature = texts.delete(:signature).presence
    @code = code.to_s
    @status = status.to_s
    raise ArgumentError, "código de hallazgo inválido: #{@code}" unless @code.match?(CODE_FORMAT)
    raise ArgumentError, "estado de hallazgo inválido: #{@status}" unless STATUSES.include?(@status)

    @title = title.to_s.squish
    raise ArgumentError, 'el hallazgo necesita título' if @title.blank?

    unknown = texts.keys - TEXTS
    raise ArgumentError, "datos de hallazgo desconocidos: #{unknown.join(', ')}" if unknown.any?

    @detail, @action, @where = TEXTS.map { |key| texts[key].presence }
    @fix = self.class.normal_fix(fix)
  end

  def self.normal_fix(fix)
    return if fix.blank?

    fix = fix.to_h.stringify_keys
    { 'key' => fix['key'].to_s, 'params' => fix['params'].to_h.stringify_keys }
  end

  def problem? = PROBLEMS.include?(status)

  # Lo que se puede aprender de este hallazgo si al usuario le funcionó (§7): solo el «qué hacer», texto nuestro.
  def learnable? = problem? && action.present?

  def to_h = { 'code' => code, 'status' => status, 'title' => title, 'detail' => detail, 'action' => action, 'where' => where }.compact
end

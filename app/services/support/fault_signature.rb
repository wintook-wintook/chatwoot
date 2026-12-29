# Fallas conocidas · K1 (docs/dali_fallas_conocidas_plan.md): la firma de un error nuestro, igual aunque su línea se mueva al publicar.
#   Support::FaultSignature.of(SupportInternalError) → 'NoMethodError|app/services/x.rb|call|strip' o nil
# Clase del error, archivo, método y, si es de los que nombran lo que faltó, ese nombre: dos «nil» distintos en un método no son la misma falla.
# nil si no se sabe dónde fue o no es nuestro (un proveedor, una llave): eso nunca se da por conocido.
module Support::FaultSignature
  FRAME = /\A(\S+):\d+ (.+)\z/
  WRAPPED = /\A(?:(?:block|rescue|ensure)(?: \(\d+ levels\))? in )+/
  NAMED = /\Aundefined (?:local variable or )?method [`'](\w+[?!=]?)'|\Auninitialized constant ([\w:]+)/

  module_function

  def of(error)
    return if error.nil? || Support::TurnReview::Errors.origin(error) != :ours

    file, method = error.frames.first.to_s.match(FRAME)&.captures
    return if method.nil?

    [error.error_class, file, method.sub(WRAPPED, '').split(/[#.]/).last, missing(error.message)].compact.join('|')
  end

  def missing(message) = message.to_s.match(NAMED)&.captures&.compact&.first
end

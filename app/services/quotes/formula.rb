# Cotizaciones › Formatos — las fórmulas de las columnas calculadas de las partidas («Importe = cantidad * precio»).
# Un evaluador propio y cerrado: solo números, las variables de la partida (VARIABLES), + - * / (también × ÷),
# paréntesis, comparaciones (> < >= <= = <>) y unas funciones (FUNCTIONS). Nada de eval: lo que no reconoce es error.
#
#   formula = Quotes::Formula.parse('redondear(cantidad * precio, 0)')   # Quotes::Formula::Error si está mal escrita
#   formula.call('cantidad' => 3, 'precio' => 99.5)                        # => 299 (BigDecimal) · nil si divide entre 0
#   Quotes::Formula.error('cantidad * precioo')                            # => «No conozco “precioo”…» · nil si está bien
#
# Solo se muestra en el documento: los totales, el IVA y la factura salen siempre del cálculo de QuoteItem.
class Quotes::Formula
  class Error < StandardError; end

  MAX_LENGTH = 200
  MAX_DEPTH = 20
  # Las de cada partida (Quotes::Document#formula_values); los % van como número: 16 = 16 %.
  VARIABLES = %w[cantidad precio precio_con_iva descuento iva importe subtotal monto_iva total costo].freeze
  FUNCTIONS = { 'redondear' => 1..2, 'min' => 1..10, 'max' => 1..10, 'abs' => 1..1, 'si' => 3..3 }.freeze
  COMPARE = { '>=' => :>=, '<=' => :<=, '<>' => :!=, '>' => :>, '<' => :<, '=' => :== }.freeze
  ADDITIVE = %w[+ -].freeze
  MULTIPLICATIVE = %w[* /].freeze
  TOKEN = %r{\s*(?:(\d+(?:\.\d+)?)|([a-záéíóúñ_][a-záéíóúñ_0-9]*)|(>=|<=|<>|[-+*/×÷()<>=,;]))}i

  def self.parse(text) = new(text)

  def self.error(text)
    parse(text)
    nil
  rescue Error => e
    e.message
  end

  attr_reader :text

  def initialize(text)
    @text = text.to_s.strip
    raise Error, 'La fórmula está vacía.' if @text.empty?
    raise Error, "La fórmula pasa de #{MAX_LENGTH} caracteres." if @text.length > MAX_LENGTH

    @tokens = tokenize(@text)
    @pos = 0
    @depth = 0
    @tree = comparison
    raise Error, "Sobra «#{peek}» al final." if peek
  end

  # values: { 'cantidad' => …, … } (las que falten valen 0). nil si divide entre cero.
  def call(values)
    BigDecimal(evaluate(@tree, values.transform_keys(&:to_s)).to_s)
  rescue ZeroDivisionError, FloatDomainError
    nil
  end

  private

  def tokenize(text)
    tokens = []
    rest = text
    until rest.strip.empty?
      match = TOKEN.match(rest)
      raise Error, "No entiendo «#{rest.strip[0]}»." unless match&.begin(0)&.zero?

      tokens << token(match)
      rest = match.post_match
    end
    tokens
  end

  def token(match)
    return [:number, BigDecimal(match[1]), match[1]] if match[1] # el texto al final, para los mensajes
    return [:name, match[2].downcase] if match[2]

    op = { '×' => '*', '÷' => '/', ';' => ',' }.fetch(match[3], match[3])
    [:op, op]
  end

  def peek = @tokens[@pos]&.last
  def peek_op = @tokens[@pos]&.first == :op ? @tokens[@pos].last : nil

  def advance
    token = @tokens[@pos]
    raise Error, 'La fórmula está incompleta.' unless token

    @pos += 1
    token
  end

  def expect(symbol)
    raise Error, "Falta «#{symbol}»." unless peek_op == symbol

    @pos += 1
  end

  def comparison
    left = additive
    return left unless COMPARE.key?(peek_op)

    [:cmp, advance.last, left, additive]
  end

  def additive
    node = term
    node = [:bin, advance.last, node, term] while ADDITIVE.include?(peek_op)
    node
  end

  def term
    node = unary
    node = [:bin, advance.last, node, unary] while MULTIPLICATIVE.include?(peek_op)
    node
  end

  def unary
    sign = peek_op
    return primary unless ADDITIVE.include?(sign)

    advance
    sign == '-' ? [:neg, unary] : unary
  end

  def primary
    @depth += 1
    raise Error, 'La fórmula tiene demasiados paréntesis.' if @depth > MAX_DEPTH

    kind, value = advance
    node = case kind
           when :number then [:num, value]
           when :name then name(value)
           else
             raise Error, "No esperaba «#{value}»." unless value == '('

             inner = comparison
             expect(')')
             inner
           end
    @depth -= 1
    node
  end

  def name(value)
    if peek_op == '('
      arity = FUNCTIONS[value]
      raise Error, "No conozco la función «#{value}». Usa: #{FUNCTIONS.keys.join(', ')}." unless arity

      args = arguments
      raise Error, "«#{value}» lleva #{arity_text(arity)}." unless arity.cover?(args.size)

      return [:fn, value, args]
    end
    raise Error, "No conozco «#{value}». Usa: #{VARIABLES.join(', ')}." unless VARIABLES.include?(value)

    [:var, value]
  end

  def arguments
    expect('(')
    args = [comparison]
    while peek_op == ','
      advance
      args << comparison
    end
    expect(')')
    args
  end

  def arity_text(range)
    return "#{range.min} dato#{'s' if range.min > 1}" if range.min == range.max

    "de #{range.min} a #{range.max} datos"
  end

  def evaluate(node, values)
    type, *rest = node
    send(:"eval_#{type}", *rest, values)
  end

  def eval_num(number, _values) = number
  def eval_var(name, values) = BigDecimal(values[name].to_s.presence || '0')
  def eval_neg(inner, values) = -evaluate(inner, values)

  def eval_bin(operator, left, right, values)
    right = evaluate(right, values)
    raise ZeroDivisionError if operator == '/' && right.zero?

    evaluate(left, values).public_send(operator, right)
  end

  def eval_cmp(operator, left, right, values)
    evaluate(left, values).public_send(COMPARE.fetch(operator), evaluate(right, values)) ? 1 : 0
  end

  def eval_fn(name, args, values)
    return evaluate(evaluate(args[0], values).nonzero? ? args[1] : args[2], values) if name == 'si'

    numbers = args.map { |arg| evaluate(arg, values) }
    return BigDecimal(numbers[0].round((numbers[1] || 2).to_i.clamp(0, 6)).to_s) if name == 'redondear'

    name == 'abs' ? numbers[0].abs : numbers.public_send(name)
  end
end

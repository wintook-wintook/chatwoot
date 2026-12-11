# frozen_string_literal: true

# Tablero de control — «Exportar a Excel» (la válvula de escape del analista): una hoja con cada indicador (valor,
# meta, color, comparativo y cómo se calculó) y otra con el detalle (desglose y lista del «quién») de cada uno. Con los
# permisos de quien lo exporta.
class Bi::Board::Export
  COLORS = { 'green' => 'Verde', 'yellow' => 'Amarillo', 'red' => 'Rojo', 'gray' => 'Gris', 'learning' => 'Aprendiendo' }.freeze

  def initialize(board, ctx, period: nil, seller_id: nil)
    @board = board
    @ctx = ctx
    @layout = Bi::Board::Layout.new(board, ctx, period: period, seller_id: seller_id)
  end

  def xlsx
    cards = @layout.call[:areas].flat_map { |a| a[:indicators] }
    Bi::XlsxWriter.new.sheet(@board.name, summary(cards)).sheet('Detalle', detail(cards)).to_s
  end

  private

  def summary(cards)
    rows = [['Indicador', 'Área', 'Valor', 'Moneda', 'Meta', 'Semáforo', 'Razón', 'Contra el anterior (%)', 'Periodo', 'Fórmula', 'Fuente']]
    cards.each do |c|
      r = c[:result].to_h
      ev = c[:evaluation].to_h
      rows << [c[:title], c[:group], r['value'], r['currency'], ev[:goal] || r['goal'], COLORS.fetch(c[:color], c[:color]), ev[:reason] || c[:error],
               r.dig('compare', 'change_pct'), [r.dig('period', 'from'), r.dig('period', 'to')].compact.join(' a '),
               r.dig('how', 'formula'), r.dig('how', 'source')]
    end
    rows
  end

  def detail(cards)
    rows = [%w[Indicador Tipo Concepto Detalle Valor Moneda]]
    cards.each do |c|
      next if c[:error]

      rows.concat(breakdown_lines(c)).concat(who_lines(c))
    end
    rows
  end

  def breakdown_lines(card)
    dim = card.dig(:metric, :dims)&.first
    return [] unless dim

    list = Bi::Query.new(@ctx, @layout.spec_for(card[:spec]).merge('dimension' => dim)).run(top: 50)['breakdown'].to_a
    list.map { |b| [card[:title], "Por #{dim}", b['label'], nil, b['value'], b['currency']] }
  end

  def who_lines(card)
    list = Bi::Query.new(@ctx, @layout.spec_for(card[:spec])).run(rows: true)['rows'].to_a
    list.map { |w| [card[:title], 'Quién', w['label'], w['detail'], w['value'], w['currency']] }
  end
end

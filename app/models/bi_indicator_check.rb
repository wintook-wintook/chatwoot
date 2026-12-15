# frozen_string_literal: true

# Tablero de control — cada revisión de un indicador con control (Bi::Controls::RunJob): el valor, el color, si se
# disparó una acción y el diagnóstico. Es la bitácora del detalle.
class BiIndicatorCheck < ApplicationRecord
  belongs_to :account
  belongs_to :bi_indicator
end

require 'administrate/field/base'

# Súper administrador › Cuenta: su sector y las capacidades prendidas (Plan-Organizador-Sectores). Solo se ve;
# las banderas de Kontrolya se cambian en «Funciones» y lo demás lo decide la empresa en Ajustes › Tu empresa.
class KontrolyaProfileField < Administrate::Field::Base
  delegate :to_s, to: :data
end

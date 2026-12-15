# frozen_string_literal: true

# La hora para la IA con su parte del día: «domingo 20 de diciembre, 16:00 (de la tarde)» (2026-12-15). Con «a las 04:00»
# la IA a veces decía «04:00 pm»; así no adivina. Solo para lo que lee la IA; al cliente se le escribe con su propio texto.
module Motor2::DayPeriod
  module_function

  def label(time) = "#{Motor2::Skills::Appointments.label(time)} (#{period(time.hour)})"

  def period(hour)
    return 'de la madrugada' if hour < 6
    return 'de la mañana' if hour < 12
    return 'de la tarde' if hour < 19

    'de la noche'
  end
end

# frozen_string_literal: true

# Motor 2.0 › Citas (2026-12-08): los horarios que se le ofrecen, repartidos. Salían 13:30, 14:00 y 14:30 del mismo día;
# ahora cada uno va al menos GAP después del anterior o en otro día, y si no alcanzan se completan con los que siguen.
#
#   Motor2::SlotSpread.call([{ slot: Time, … }, …], 3) → los 3 elegidos, en orden
module Motor2::SlotSpread
  GAP = 2.hours

  module_function

  # Los libres desde ese momento y también los del día siguiente: el servicio de horarios solo regresa los primeros 5
  # (que suelen ser seguidos), y así hay de dónde repartir.
  def candidates(service, from)
    first = service.call(from: from)
    return first if first.empty?

    (first + service.call(from: (first.last[:slot] + 1.day).beginning_of_day)).uniq { |row| row[:slot] }
  end

  def call(list, count)
    picked = []
    list.each do |row|
      picked << row if apart?(picked.last, row)
      break if picked.size == count
    end
    (picked + (list - picked)).first(count).sort_by { |row| row[:slot] }
  end

  def apart?(previous, row)
    return true if previous.nil?

    row[:slot] >= previous[:slot] + GAP || row[:slot].to_date != previous[:slot].to_date
  end
end

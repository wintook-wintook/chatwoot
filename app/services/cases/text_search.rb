# frozen_string_literal: true

# Casos por folio, título o nombre del contacto (ILIKE). Lo usa «Ligar a un caso» de una tarea sin caso
# (agenda_items/cases?q=).
#   Cases::TextSearch.call(scope, 'OPB-0001') → relación filtrada
module Cases::TextSearch
  def self.call(scope, text)
    scope.left_joins(:contact).where('case_tickets.folio ILIKE :q OR case_tickets.title ILIKE :q OR contacts.name ILIKE :q',
                                     q: "%#{ActiveRecord::Base.sanitize_sql_like(text.to_s.strip)}%")
  end
end

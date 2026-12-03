# frozen_string_literal: true

# Control de viáticos — anticipos, reembolsos y saldos.
#   assign_advance!(expense)          el gasto cae en las fechas de un anticipo abierto de la misma persona: va contra él
#   reimburse!(account, person, by:)  lo aprobado sin anticipo de esa persona → reembolsado
#   settle!(advance, by:)             cierra el viaje: lo aprobado del anticipo queda comprobado (reembolsado); el saldo
#                                     dice si la persona regresa dinero (> 0) o se le debe (< 0)
#   balances(account)                 por persona: por reembolsar (aprobado sin anticipo) y anticipos abiertos con su saldo
module TravelExpenses::Ledger
  module_function

  def person_scope(scope, person)
    person[:user_id].present? ? scope.where(user_id: person[:user_id]) : scope.where(contact_id: person[:contact_id])
  end

  def assign_advance!(expense)
    advance = person_scope(expense.account.travel_advances.open, user_id: expense.user_id, contact_id: expense.contact_id)
              .where('starts_on <= :d AND ends_on >= :d', d: expense.spent_on).order(:starts_on).first
    expense.update_columns(travel_advance_id: advance&.id) # rubocop:disable Rails/SkipsModelValidations
  end

  def reimburse!(account, person, by:)
    scope = person_scope(account.travel_expenses.where(status: 'approved', travel_advance_id: nil), person)
    scope.update_all(status: 'reimbursed', reimbursed_at: Time.current, reimbursed_by_id: by.id) # rubocop:disable Rails/SkipsModelValidations
  end

  def settle!(advance, by:)
    advance.travel_expenses.where(status: 'approved')
           .update_all(status: 'reimbursed', reimbursed_at: Time.current, reimbursed_by_id: by.id) # rubocop:disable Rails/SkipsModelValidations
    advance.update!(status: 'settled', settled_at: Time.current, settled_by: by)
  end

  def balances(account)
    owed = account.travel_expenses.where(status: 'approved', travel_advance_id: nil)
                  .group(:user_id, :contact_id).sum(:amount)
    rows = owed.map { |(user_id, contact_id), amount| { user_id: user_id, contact_id: contact_id, to_reimburse: amount.to_f } }
    advances = account.travel_advances.open.includes(:user, :contact).map { |a| advance_json(a) }
    { to_reimburse: with_names(account, rows), advances: advances }
  end

  def advance_json(advance)
    { id: advance.id, person: advance.person_name, user_id: advance.user_id, contact_id: advance.contact_id,
      amount: advance.amount.to_f, spent: advance.spent.to_f, balance: advance.balance.to_f, purpose: advance.purpose,
      starts_on: advance.starts_on, ends_on: advance.ends_on, status: advance.status }
  end

  def with_names(account, rows)
    users = account.users.where(id: rows.pluck(:user_id).compact).pluck(:id, :name).to_h
    contacts = account.contacts.where(id: rows.pluck(:contact_id).compact).pluck(:id, :name).to_h
    rows.map { |r| r.merge(person: users[r[:user_id]] || contacts[r[:contact_id]]) }.sort_by { |r| -r[:to_reimburse] }
  end
end

# frozen_string_literal: true

# «Crear cotización» desde Horas por cobrar (F1.3): una cotización borrador del cliente con una partida de horas
# (el producto de la tarifa de la cuenta, cantidad = horas del mes, precio = su tarifa) y en notas el desglose por
# caso. Necesita un contacto: el de la fila o, si es de una organización, su primer contacto.
class BillableHours::QuoteMaker
  class Error < StandardError; end

  def initialize(account, user, row, month)
    @account = account
    @user = user
    @row = row
    @month = month
  end

  def call
    raise Error, I18n.t('billable_hours.errors.nothing') if @row.nil? || @row[:hours].to_f <= 0

    contact = find_contact
    raise Error, I18n.t('billable_hours.errors.no_contact') unless contact

    quote = Quotes::Builder.new(@account, @user).create!(quote_attrs(contact), create_opportunity: false)
    quote.items.create!(item_attrs)
    quote.recalculate!
    quote
  end

  private

  def find_contact
    if @row[:contact]
      @account.contacts.find_by(id: @row[:contact][:id])
    elsif @row[:organization]
      @account.contacts.where(organization_id: @row[:organization][:id]).order(:id).first
    end
  end

  def quote_attrs(contact)
    { contact_id: contact.id, organization_id: @row.dig(:organization, :id) || contact.organization_id, assignee_id: @user.id,
      currency: @row[:currency], notes: notes }
  end

  def notes
    lines = ["Horas de #{Date.strptime(@month, '%Y-%m').strftime('%m/%Y')}:"]
    @row[:cases].each { |c| lines << "• #{c[:folio]} #{c[:title]}: #{hours(c[:minutes])} h" }
    lines << "• Actividades sin caso: #{hours(@row[:activity_minutes])} h" if @row[:activity_minutes].to_i.positive?
    lines.join("\n").first(4000)
  end

  def hours(minutes) = (minutes.to_i / 60.0).round(2)

  def item_attrs
    item = BillableHours.item(@account)
    base = { account_id: @account.id, quantity: @row[:hours], position: 0, discount_percent: 0, unit_price: @row[:rate] }
    return base.merge(description: I18n.t('billable_hours.item_name'), tax_percent: 0) unless item

    base.merge(catalog_item_id: item.id, description: item.name, kind: item.kind, unit: item.unit,
               tax_percent: item.quote_tax_percent, tax_rate_id: item.effective_tax_rate&.id, withholdings: item.quote_withholdings,
               extra_taxes: item.quote_extra_taxes)
  end
end

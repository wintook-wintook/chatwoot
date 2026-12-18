# frozen_string_literal: true

# CrmZeus S1 corregido — liga cada vendedor (agente) del ERP con un usuario de la cuenta: account_users.erp_seller_id.
# En develop el vendedor es un usuario (organizations.owner_id, quotes.assignee_id), así que aquí no se crea nada: si
# falta alguien se da de alta en Agentes y luego se liga. Un vendedor sin usuario es válido.
class Crm::Sync::SellerLinks
  # sellers: los del ERP, recién leídos ([{ 'erp_id', 'code', 'name' }]).
  def initialize(account, sellers)
    @account = account
    @sellers = sellers
  end

  def as_json(*)
    { sellers: @sellers, users: users }
  end

  # links: [{ 'erp_id' => '7', 'user_id' => 3 }]. Guarda la pantalla completa: quien no viene queda sin liga.
  def save!(links)
    wanted = wanted_links(links)
    ActiveRecord::Base.transaction do
      changed = @account.account_users.reject { |member| member.erp_seller_id == wanted[member.user_id] }
      # Primero se sueltan todas, para poder intercambiar vendedores sin chocar con el índice único.
      @account.account_users.where(id: changed.map(&:id)).update_all(erp_seller_id: nil) # rubocop:disable Rails/SkipsModelValidations
      changed.each { |member| member.reload.update!(erp_seller_id: wanted[member.user_id]) if wanted[member.user_id] }
    end
  rescue ActiveRecord::RecordInvalid => e
    raise Crm::Sync::Error, e.record.errors.full_messages.to_sentence
  rescue ActiveRecord::RecordNotUnique
    raise Crm::Sync::Error, 'Otra persona cambió las ligas al mismo tiempo. Vuelve a leer los vendedores.'
  end

  private

  def users
    @account.account_users.includes(:user).select(&:user).sort_by { |member| member.user.name.to_s.downcase }.map do |member|
      { id: member.user_id, name: member.user.name, email: member.user.email, erp_seller_id: member.erp_seller_id }
    end
  end

  # { user_id => erp_id }
  def wanted_links(links)
    pairs = links.filter_map { |link| [link['user_id'].to_i, link['erp_id'].to_s] if link['user_id'].present? }
    check_erp_ids!(pairs.map(&:last))
    check_user_ids!(pairs.map(&:first))
    pairs.to_h
  end

  def check_erp_ids!(ids)
    raise Crm::Sync::Error, 'Un vendedor del ERP viene más de una vez.' if ids.uniq.size != ids.size
    return if (ids - @sellers.pluck('erp_id')).empty?

    raise Crm::Sync::Error, 'Un vendedor ya no existe en el ERP. Vuelve a leer los vendedores.'
  end

  def check_user_ids!(ids)
    raise Crm::Sync::Error, 'Un usuario solo puede tener un vendedor del ERP.' if ids.uniq.size != ids.size
    return if (ids - @account.account_users.pluck(:user_id)).empty?

    raise Crm::Sync::Error, 'Un usuario ya no pertenece a la cuenta. Vuelve a leer los vendedores.'
  end
end

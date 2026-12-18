# frozen_string_literal: true

# Lo incluye ConversationFinder.
module ConversationFinderCampaignTab
  private

  # «En campaña» (2026-12-18): las conversaciones sin responsable que una campaña sigue atendiendo (marca «ai_campaign»,
  # que se quita al entregarla o al terminar) no se mezclan con «Sin asignar» ni «Todas»; tienen su pestaña, que solo ven
  # el Administrador y el Supervisor (es de marketing). Al asignarse a alguien pasan a su «Mías». En búsquedas, menciones
  # y vistas de una conversación por su origen se dejan como siempre.
  CAMPAIGN_TAB = 'campaign'
  CAMPAIGN_ROLES = %w[administrator supervisor].freeze

  CAMPAIGN_SQL = "conversations.assignee_id IS NULL AND conversations.additional_attributes ? 'ai_campaign'"

  def campaign_scope = @conversations.where(CAMPAIGN_SQL)

  def separates_campaigns? = params[:q].blank? && params[:conversation_type] != 'mention' && params[:source_id].blank?

  def sees_campaign_tab? = CAMPAIGN_ROLES.include?(Access::Grant.for(Current.account_user).role_key)

  def in_campaign_count
    separates_campaigns? && sees_campaign_tab? ? campaign_scope.count : 0
  end

  # Las saca de las demás pestañas; si se pidió «En campaña», la lista es esa (los números de las otras no cambian).
  def separate_campaign_conversations
    return unless separates_campaigns?

    @campaign_list = (sees_campaign_tab? ? campaign_scope : @conversations.none) if @assignee_type == CAMPAIGN_TAB
    @conversations = @conversations.where.not(CAMPAIGN_SQL)
  end
end

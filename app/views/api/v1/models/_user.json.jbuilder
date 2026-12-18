json.access_token resource.access_token.token
# Cuentas alternas: al iniciar sesión nunca se cae en una alterna, sino en su principal.
active_account = resource.active_account_user&.account
json.account_id active_account&.parent_account_id || active_account&.id
json.available_name resource.available_name
json.avatar_url resource.avatar_url
json.confirmed resource.confirmed?
json.display_name resource.display_name
json.message_signature resource.message_signature
json.email resource.email
json.hmac_identifier resource.hmac_identifier if GlobalConfig.get('CHATWOOT_INBOX_HMAC_KEY')['CHATWOOT_INBOX_HMAC_KEY'].present?
json.id resource.id
json.inviter_id resource.active_account_user&.inviter_id
json.name resource.name
json.provider resource.provider
json.pubsub_token resource.pubsub_token
json.custom_attributes resource.custom_attributes if resource.custom_attributes.present?
json.can_publish_prompts resource.can_publish_prompts? # proyecto@publicar_prompts
json.role resource.active_account_user&.role
json.ui_settings resource.ui_settings
json.uid resource.uid
json.type resource.type
json.accounts do
  json.array! resource.account_users do |account_user|
    json.id account_user.account_id
    json.name account_user.account.name
    json.status account_user.account.status
    # Cuentas alternas: de qué principal es (el selector las pone debajo de ella)
    json.parent_account_id account_user.account.parent_account_id
    json.active_at account_user.active_at
    json.role account_user.role
    json.permissions account_user.permissions
    json.access account_user.access_grant.to_h # Plan-Roles-Permisos
    # the actual availability user has configured
    json.availability account_user.availability
    # availability derived from presence
    json.availability_status account_user.availability_status
    json.auto_offline account_user.auto_offline
    json.partial! 'api/v1/models/account_user', account_user: account_user if ChatwootApp.enterprise?
  end
end

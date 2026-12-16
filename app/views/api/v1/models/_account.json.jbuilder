json.auto_resolve_duration resource.auto_resolve_duration
json.created_at resource.created_at
if resource.custom_attributes.present?
  json.custom_attributes do
    json.plan_name resource.custom_attributes['plan_name']
    json.subscribed_quantity resource.custom_attributes['subscribed_quantity']
    json.subscription_status resource.custom_attributes['subscription_status']
    json.subscription_ends_on resource.custom_attributes['subscription_ends_on']
    json.industry resource.custom_attributes['industry'] if resource.custom_attributes['industry'].present?
    json.company_size resource.custom_attributes['company_size'] if resource.custom_attributes['company_size'].present?
    json.timezone resource.custom_attributes['timezone'] if resource.custom_attributes['timezone'].present?
    json.logo resource.custom_attributes['logo'] if resource.custom_attributes['logo'].present?
    json.onboarding_step resource.custom_attributes['onboarding_step'] if resource.custom_attributes['onboarding_step'].present?
  end
end
json.domain @account.domain
json.features @account.enabled_features
# Plan-Organizador-Sectores. «hourly_billing»: ya cobra por hora (Horas por cobrar en el menú; BillableHours.in_use?).
json.capabilities @account.capabilities.enabled + (BillableHours.in_use?(@account) ? ['hourly_billing'] : [])
# 2026-12-15: de qué módulo es cada capacidad, para decir «El módulo … no está activo» a quien no es Administrador.
json.capability_modules Kontrolya::Modules.names_by_capability
# Tope por archivo en conversaciones (Súper Administrador, 2026-12-16; vacío = 16 MB). El canal puede aceptar menos.
json.chat_file_mb UploadRules.chat_max_mb(@account)
json.internal_org_ids @account.internal_org_ids # «Uso interno»: etiqueta en Clientes, casos y taller
json.internal_chat_enabled @account.internal_chat_enabled # feat/chat_interno
json.brand do # feat/apariencia B1
  json.tint @account.brand_tint
  json.logo_url @account.brand_logo_url
end
json.id @account.id
json.locale @account.locale
json.name @account.name
json.support_email @account.support_email
json.status @account.status
json.cache_keys @account.cache_keys

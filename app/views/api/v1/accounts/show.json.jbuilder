json.partial! 'api/v1/models/account', formats: [:json], resource: @account
json.latest_chatwoot_version @latest_chatwoot_version
json.partial! 'enterprise/api/v1/accounts/partials/account', account: @account if ChatwootApp.enterprise?
json.ai_health Kontrolya::AiHealth.payload(@account) # aviso rojo «la IA está detenida»
json.ai_available Kontrolya::AiTrial.available?(@account) # su llave de OpenAI o Dali incluido (2026-12-09)
json.storage Accounts::StorageUsage.payload(@account) if @account.account_users.find_by(user_id: Current.user&.id)&.administrator? # aviso de espacio (2026-12-11)
json.ai_courtesy Kontrolya::AiCourtesy.courtesy(@account).slice(:state, :until, :days_left, :days, :offer) # IA de cortesía (2026-12-16)

# Agente de soporte (docs/agente_soporte_plan.md F1/F7): lo que le salió en pantalla a alguien.
FactoryBot.define do
  factory :support_error_event_row, class: 'SupportErrorEvent' do
    account
    user { association :user, account: account }
    http_method { 'POST' }
    resource { 'contacts' }
    action { 'create' }
    status { 500 }
    reason { 'server_error' }
    occurrences { 1 }
    last_at { Time.current }
  end
end

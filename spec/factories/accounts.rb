# frozen_string_literal: true

FactoryBot.define do
  factory :account do
    sequence(:name) { |n| "Account #{n}" }
    status { 'active' }
    domain { 'test.com' }
    support_email { 'support@test.com' }
    # Las pruebas trabajan con todo prendido (como las cuentas de antes); una cuenta nueva de verdad arranca en
    # «Por elegir» (Account#start_with_included).
    custom_attributes { { 'kontrolya' => { 'sector' => 'general' } } }
  end
end

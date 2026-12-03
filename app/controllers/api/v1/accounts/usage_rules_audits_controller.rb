# frozen_string_literal: true

# Reglas de uso (N-REGLAS) — Inicio › Mi resumen › Reglas de uso.
#   GET /usage_rules_audit?team_id=            → cómo va cada persona (lo que su rol deja ver)
#   GET /usage_rules_audit/items?rule=&user_id= → lo que no cumple, para corregirlo
# Quién ve a quién lo decide UsageRules::Audit con Roles y permisos (por área de la regla).
class Api::V1::Accounts::UsageRulesAuditsController < Api::V1::Accounts::BaseController
  def show
    render json: audit.build
  end

  def items
    render json: { items: audit.items(rule: params[:rule], user_id: params[:user_id].presence || current_user.id) }
  end

  private

  def audit
    UsageRules::Audit.new(account: Current.account, user: current_user, team_id: params[:team_id])
  end
end

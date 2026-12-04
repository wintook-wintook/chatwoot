# frozen_string_literal: true

# Plan-Organizador-Sectores §8 — una capacidad apagada (Ajustes › Tu empresa › Capacidades) también se apaga en el
# servidor, no solo en el menú. Responde 403 con { error, capability } para que la pantalla diga «Esta parte está
# apagada» en lugar de un error.
#
#   requires_capability :field                         # todas las acciones
#   requires_capability :equipment, except: :index     # lo que otras pantallas comparten se deja
module RequiresCapability
  extend ActiveSupport::Concern

  class_methods do
    def requires_capability(key, **options)
      before_action(options) { capability_off!(key) unless Current.account.capability?(key) }
    end
  end

  private

  def capability_off!(key)
    name = Kontrolya::Capabilities::CATALOG.dig(key.to_s, 'name')
    render json: { error: I18n.t('capabilities.turned_off', name: name), capability: key.to_s }, status: :forbidden
  end
end

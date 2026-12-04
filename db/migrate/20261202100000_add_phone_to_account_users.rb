# Cotizaciones › Formatos — el teléfono de trabajo del agente en esta cuenta (el que se da a los clientes: sale en
# la línea del vendedor de la cotización). Lo captura el administrador en Ajustes › Agentes.
class AddPhoneToAccountUsers < ActiveRecord::Migration[7.0]
  def change
    add_column :account_users, :phone, :string
  end
end

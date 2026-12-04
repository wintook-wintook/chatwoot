# Catálogos › Condiciones de pago — «Contado», «Crédito 30 días»… La cotización guarda cuál se eligió y una copia del
# nombre (lo enviado no cambia si después se renombra); el cliente (organización) puede tener la suya, que toman sus
# cotizaciones nuevas. Una de la cuenta puede ser la predeterminada.
class CreatePaymentTerms < ActiveRecord::Migration[7.0]
  def change
    create_table :payment_terms do |t|
      t.references :account, null: false, foreign_key: true
      t.string :name, null: false, limit: 60
      t.boolean :active, null: false, default: true
      t.boolean :is_default, null: false, default: false
      t.timestamps
    end
    add_index :payment_terms, 'account_id, LOWER(name)', unique: true, name: 'index_payment_terms_on_account_and_name'

    add_reference :quotes, :payment_term, foreign_key: { on_delete: :nullify }
    add_column :quotes, :payment_term_name, :string, limit: 60
    add_reference :organizations, :payment_term, foreign_key: { on_delete: :nullify }
  end
end

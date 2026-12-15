# Expediente del cliente (2026-12-10): un renglón por archivo de un cliente, venga de donde venga (lo que sube en su
# portal, los adjuntos de sus conversaciones, la bitácora de la orden, los reportes, pagos y vencimientos, o lo que se
# sube directo). Apunta al archivo que ya está guardado (storage_attachment_id / blob_id): no lo copia. Si el archivo de
# origen se borra, su renglón se va con él (ON DELETE CASCADE).
# 2026-12-11: lo que se sube a mano va al Google Drive de la empresa (storage drive) o es una liga (storage link): de
# esos solo guardamos external_url / external_id, sin blob. drive_connections: el Drive conectado de cada cuenta.
class CreateClientFiles < ActiveRecord::Migration[7.0]
  def change # rubocop:disable Metrics/MethodLength, Metrics/AbcSize
    create_table :client_files do |t|
      t.references :account, null: false, foreign_key: true, index: false
      t.references :organization, foreign_key: { on_delete: :nullify }, index: false
      t.references :contact, foreign_key: { on_delete: :nullify }, index: false
      t.references :case_ticket, foreign_key: { on_delete: :nullify }, index: false
      t.references :conversation, foreign_key: { on_delete: :nullify }, index: false
      t.references :storage_attachment, foreign_key: { to_table: :active_storage_attachments, on_delete: :cascade },
                                        index: { unique: true }
      t.references :blob, foreign_key: { to_table: :active_storage_blobs, on_delete: :cascade }, index: false
      t.references :category, foreign_key: { to_table: :crm_lookups, on_delete: :nullify }, index: false
      t.references :user, foreign_key: { on_delete: :nullify }, index: false
      t.references :sender_contact, foreign_key: { to_table: :contacts, on_delete: :nullify }, index: false
      t.string :source, null: false
      t.string :direction, null: false, default: 'team'
      t.string :name, null: false
      t.string :storage, null: false, default: 'local'
      t.string :external_url, limit: 2048
      t.string :external_id
      t.string :mime_type
      t.bigint :byte_size
      t.string :checksum
      t.boolean :visible_to_client, null: false, default: false
      t.datetime :hidden_at
      t.datetime :occurred_at, null: false
      t.timestamps
    end
    add_index :client_files, %i[account_id organization_id]
    add_index :client_files, %i[account_id contact_id]
    add_index :client_files, %i[account_id case_ticket_id]
    add_index :client_files, %i[account_id conversation_id]
    add_index :client_files, %i[account_id checksum]

    create_table :drive_connections do |t|
      t.references :account, null: false, foreign_key: true, index: { unique: true }
      t.references :user, foreign_key: { on_delete: :nullify }, index: false
      t.string :google_email, null: false
      t.jsonb :tokens, null: false, default: {}
      t.jsonb :folders, null: false, default: {}
      t.timestamps
    end
  end
end

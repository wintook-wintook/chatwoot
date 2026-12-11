# frozen_string_literal: true

# == Schema Information
#
# Table name: drive_connections
#
#  id           :bigint           not null, primary key
#  folders      :jsonb            not null
#  google_email :string           not null
#  tokens       :jsonb            not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  account_id   :bigint           not null
#  user_id      :bigint
#
# Indexes
#
#  index_drive_connections_on_account_id  (account_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#
# El Google Drive de la empresa (2026-12-11) — una conexión por cuenta, la hace el Administrador en
# Ajustes › Tu empresa. Lo que el equipo sube al expediente (pestaña «Archivos») y lo que el cliente sube en
# «Mis documentos» de su portal se guarda ahí, en Kontrolya / <organización o contacto> / <caso>; nosotros solo
# guardamos la liga. Permiso drive.file: Kontrolya solo ve lo que crea o lo que alguien elige con «Elegir de Drive».
#   tokens   access_token, refresh_token, expires_at
#   folders  { 'root' => id, 'org:12' => id, 'contact:5' => id, 'case:44' => id } (carpetas que ya creamos)
class DriveConnection < ApplicationRecord
  SCOPES = %w[https://www.googleapis.com/auth/drive.file openid email].freeze

  belongs_to :account
  belongs_to :user, optional: true

  validates :google_email, presence: true
  validates :account_id, uniqueness: true

  def access_token = tokens['access_token']
  def refresh_token = tokens['refresh_token']

  def token_expired?
    at = tokens['expires_at']
    at.blank? || Time.zone.parse(at) < 5.minutes.from_now
  end

  def update_tokens(access_token:, refresh_token: nil, expires_at: nil)
    new_tokens = tokens.merge('access_token' => access_token, 'expires_at' => (expires_at || 1.hour.from_now).utc.iso8601)
    new_tokens['refresh_token'] = refresh_token if refresh_token.present?
    update!(tokens: new_tokens)
  end

  def remember_folder(key, id) = update_columns(folders: folders.merge(key => id)) # rubocop:disable Rails/SkipsModelValidations

  def as_json_for_settings = { connected: true, google_email: google_email, connected_by: user&.name, connected_at: created_at }
end

# frozen_string_literal: true

# Expediente del cliente (2026-12-10): cada archivo adjuntado entra a su expediente (ClientFiles::Hook).
ActiveSupport.on_load(:active_storage_attachment) do
  after_create_commit { ClientFiles::Hook.created(self) }
end

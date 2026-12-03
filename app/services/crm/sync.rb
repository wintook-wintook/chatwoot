# frozen_string_literal: true

# CrmZeus S1 — sincronización desde el ERP (lectores por ERP, escritura común en las tablas crm_*).
module Crm::Sync
  # Error que se le muestra al usuario tal cual (sin conexión, otra empresa, ERP no disponible…).
  Error = Class.new(StandardError)
end

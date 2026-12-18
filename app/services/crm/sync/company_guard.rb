# frozen_string_literal: true

# CrmZeus S1 — que no se mezclen empresas (decisión 2026-12-02). master2 escribe un LIGA_ID en el ERP
# (REGISTROS_ZEUS) y al entrar lo compara; aquí, sin escribir en el ERP, se guarda la «huella» de la empresa en
# crm_settings.erp_fingerprint la primera vez y se compara antes de cada sincronización. Así se detecta tanto cambiar
# la conexión en Parámetros como editar la conexión para que apunte a otra base. Misma empresa en otro servidor → sigue.
class Crm::Sync::CompanyGuard
  # Otra empresa: la pantalla ofrece «Desligar todo».
  Mismatch = Class.new(Crm::Sync::Error)

  def initialize(setting)
    @setting = setting
  end

  # La de Ajustes › Integraciones › Sistema administrativo (ERP), lista para leer; si no hay o está inactiva →
  # Crm::Sync::Error.
  def connection
    connection = @setting.external_db_connection
    raise Crm::Sync::Error, 'Configura el ERP en Ajustes → Integraciones → Sistema administrativo (ERP).' unless connection
    raise Crm::Sync::Error, "La conexión «#{connection.name}» está inactiva." unless connection.active?

    connection
  end

  # Compara la empresa del ERP con la huella; la primera vez la guarda.
  def check!(company, erp_type)
    current = company.merge('erp_type' => erp_type)
    stored = @setting.erp_fingerprint
    return @setting.update!(erp_fingerprint: current) if stored.blank?
    return if same?(stored, current)

    raise Mismatch, "La conexión apunta a otra empresa (#{label(current)}); lo sincronizado es de #{label(stored)}. " \
                    'Para empezar con la nueva empresa, usa «Desligar todo».'
  end

  private

  # El id único de la empresa (Contpaq CGUIDEMPRESA) manda; si el ERP no lo tiene, el RFC.
  def same?(stored, current)
    return false unless stored['erp_type'] == current['erp_type']
    return stored['guid'] == current['guid'] if stored['guid'].present? && current['guid'].present?

    stored['rfc'].to_s.casecmp(current['rfc'].to_s).zero?
  end

  def label(company)
    [company['name'], ("RFC #{company['rfc']}" if company['rfc'].present?)].compact.join(', ')
  end
end

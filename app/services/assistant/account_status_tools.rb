# frozen_string_literal: true

# Asistente (Dali) — «¿qué módulos tengo?», «¿cuántos días de IA me quedan?», «¿por qué no puedo delegar?» (2026-12-16).
# Solo lectura: Dali explica y dice dónde se cambia (los módulos los prende el Administrador en Ajustes › Tu empresa ›
# Módulos; la IA de cortesía se activa en Integraciones › OpenAI). Se incluye en Assistant::Tools.
# whats_new: «¿qué hay de nuevo?» → las novedades de su capacitación (Academy::News) y la versión de Kontrolya.
module Assistant::AccountStatusTools
  ACCOUNT_STATUS_READ_TOOLS = %w[account_status whats_new].freeze

  def tool_account_status(_args)
    { modules: account_modules, ai: account_ai, chat_file_mb: UploadRules.chat_max_mb(@account),
      storage: storage,
      where: { modules: 'Ajustes › Tu empresa › Módulos (solo el Administrador)', ai: 'Ajustes › Integraciones › OpenAI' },
      you_are_admin: @grant.admin?, kontrolya_version: Academy::Versions.current&.version }.compact
  end

  # Las que no ha visto primero; las correcciones solo al Administrador (Academy::News ya las filtra).
  def tool_whats_new(args)
    news = Academy::News.new(account: @account, user: @user, grant: @grant).call
    versions = news[:versions].first(args['all'] ? 5 : 1).map do |v|
      items = v[:items].map { |i| i.slice(:title, :module_title, :kind, :text, :seen, :important) }
      { version: v[:version], date: v[:date], summary: v[:summary], news: items, corrections: v[:corrections].presence }.compact
    end
    { kontrolya_version: news[:version], not_seen: news[:pending], versions: versions,
      where: 'Mi capacitación › Novedades (el megáfono de la barra de arriba); ahí se marca «Ya lo vi».' }
  end

  private

  def account_modules
    modules = Kontrolya::Modules.new(@account)
    Kontrolya::Modules::CATALOG.map { |key, mod| { key: key, name: mod['name'], on: modules.open?(key) } }
  end

  def storage
    data = Accounts::StorageUsage.payload(@account)
    { used_gb: (data[:used] / 1.gigabyte.to_f).round(2), limit_gb: (data[:limit] / 1.gigabyte.to_f).round(2), percent: data[:percent] }
  end

  def account_ai
    courtesy = Kontrolya::AiCourtesy.courtesy(@account)
    courtesy.slice(:state, :until, :days_left, :offer, :days).merge(
      meaning: { 'own' => 'usa su propia cuenta de OpenAI', 'active' => 'usa la IA de cortesía de Kontrolya',
                 'used' => 'ya usó su IA de cortesía; necesita conectar su OpenAI',
                 'available' => 'no tiene IA; puede activar una vez la IA de cortesía' }[courtesy[:state]]
    ).compact
  end
end

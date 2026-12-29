# Investigador de soporte · F6: trabajos en segundo plano que fallaron (por reintentar o muertos) de ESA empresa.
# La cola es de todas las empresas: solo salen los que dicen de quién son (el registro o el account_id que llevan). De los demás
# solo se dice cuántos hay. Nunca salen los argumentos.
class Support::Investigator::FailedJobs
  SCAN = 1_000
  LIMIT = 20

  def initialize(account)
    @account_id = account.id
    @accounts = Support::JobAccounts.new
  end

  def call(name: nil)
    owned = { mine: [], unknown: 0 }
    { 'por reintentar' => Sidekiq::RetrySet.new, 'sin más reintentos' => Sidekiq::DeadSet.new }.each do |state, set|
      set.first(SCAN).each { |job| sort(job, state, name, owned) }
    end
    { trabajos: owned[:mine].first(LIMIT), encontrados: owned[:mine].size, sin_empresa_conocida: owned[:unknown] }
  end

  private

  def sort(job, state, name, owned)
    return if name.present? && job.display_class.to_s.downcase.exclude?(name.to_s.downcase)

    owners = @accounts.ids(job.item['args']).uniq
    return owned[:unknown] += 1 if owners.empty?

    owned[:mine] << line(job, state) if owners == [@account_id]
  end

  def line(job, state)
    item = job.item
    { trabajo: job.display_class, cola: job.queue, estado: state, error: item['error_class'], mensaje: item['error_message'].to_s.truncate(500),
      intentos: item['retry_count'].to_i + 1, fallo: Time.zone.at((item['failed_at'] || item['created_at']).to_f).iso8601 }
  end
end

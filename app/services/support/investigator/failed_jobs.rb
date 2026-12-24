# Investigador de soporte · F6: trabajos en segundo plano que fallaron (por reintentar o muertos) de ESA empresa.
# La cola es de todas las empresas: solo salen los que dicen de quién son (el registro o el account_id que llevan). De los demás
# solo se dice cuántos hay. Nunca salen los argumentos.
class Support::Investigator::FailedJobs
  SCAN = 1_000
  LIMIT = 20
  DEPTH = 6

  def initialize(account)
    @account_id = account.id
    @owners = {}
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

    owners = accounts_in(job.item['args']).uniq
    return owned[:unknown] += 1 if owners.empty?

    owned[:mine] << line(job, state) if owners == [@account_id]
  end

  def line(job, state)
    item = job.item
    { trabajo: job.display_class, cola: job.queue, estado: state, error: item['error_class'], mensaje: item['error_message'].to_s.truncate(500),
      intentos: item['retry_count'].to_i + 1, fallo: Time.zone.at((item['failed_at'] || item['created_at']).to_f).iso8601 }
  end

  def accounts_in(value, depth = 0)
    return [] if depth > DEPTH

    case value
    when Array then value.flat_map { |item| accounts_in(item, depth + 1) }
    when Hash then [explicit(value)].compact + accounts_in(value.values, depth)
    when %r{\Agid://} then [owner_of(value)].compact
    else []
    end
  end

  def explicit(hash) = hash['account_id'].to_s.match?(/\A\d+\z/) ? hash['account_id'].to_i : nil

  def owner_of(gid)
    @owners.fetch(gid) do
      record = GlobalID::Locator.locate(gid)
      @owners[gid] = record.is_a?(Account) ? record.id : record.try(:account_id)
    end
  rescue ActiveRecord::RecordNotFound, NameError
    @owners[gid] = nil
  end
end

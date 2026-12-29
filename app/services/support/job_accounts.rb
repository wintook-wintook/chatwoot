# Soporte: de qué empresa es un trabajo en segundo plano, por lo que lleva: un account_id o un registro.
# Lo usan el investigador (FailedJobs) y Support::InternalErrors.
#   Support::JobAccounts.new.ids(args)    → [2, 2, 7]
#   Support::JobAccounts.new.only(args)  → la empresa si es una sola; si no, nil
class Support::JobAccounts
  DEPTH = 6

  def initialize
    @owners = {}
  end

  def ids(value, depth = 0)
    return [] if depth > DEPTH

    case value
    when Array then value.flat_map { |item| ids(item, depth + 1) }
    when Hash then [explicit(value)].compact + ids(value.values, depth)
    when %r{\Agid://} then [owner_of(value)].compact
    else []
    end
  end

  def only(value)
    found = ids(value).uniq
    found.first if found.one?
  end

  private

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

# Investigador de soporte · F6: buscar y leer el código de esta instancia. Solo carpetas y tipos permitidos: ni .env, ni credenciales, ni
# registros, ni historial de git, ni nada que esté fuera (tampoco por un acceso directo). Nunca ejecuta nada.
class Support::Investigator::SourceCode
  FOLDERS = %w[app lib config/support].freeze
  FILES = %w[config/routes.rb config/schedule.yml config/sidekiq.yml db/schema.rb].freeze
  TYPES = %w[.rb .rake .vue .js .erb .jbuilder .liquid .yml].freeze
  FORBIDDEN = %r{(\A|/)\.|credential|secret|\.(key|pem|enc)\z}i
  MATCHES = 40
  LINES = 200
  LINE_MAX = 240
  FILE_MAX = 1.megabyte
  QUERY = (3..120)

  def initialize(root: Rails.root)
    @root = Pathname(root).realpath
  end

  def search(query:, folder: nil)
    text = query.to_s.strip
    raise Support::Investigator::Denied, "Busca un texto de #{QUERY.min} a #{QUERY.max} letras." unless QUERY.cover?(text.length)

    needle = text.downcase
    found = []
    files(folder).each do |path|
      found.concat(matches_in(path, needle))
      break if found.size >= MATCHES
    end
    { resultados: found.first(MATCHES), hay_mas: found.size >= MATCHES }
  end

  def read(path:, from: 1)
    file = allowed!(path)
    lines = file.readlines(chomp: true)
    start = from.to_i.clamp(1, [lines.size, 1].max)
    part = lines[(start - 1), LINES].to_a
    { archivo: relative(file), lineas_en_total: lines.size, desde: start,
      texto: Support::Investigator::Redactor.code(part.each_with_index.map { |line, i| "#{start + i}: #{line.truncate(LINE_MAX)}" }.join("\n")) }
  end

  private

  def relative(file) = file.relative_path_from(@root).to_s

  def allowed!(path)
    file = @root.join(path.to_s.delete("\0")).realpath
    return file if permitted?(file)

    raise Support::Investigator::Denied, 'Ese archivo no está permitido.'
  rescue Errno::ENOENT, Errno::ENOTDIR, Errno::ELOOP, Errno::ENAMETOOLONG, Errno::EACCES
    raise Support::Investigator::Denied, 'Ese archivo no existe o no está permitido.'
  end

  # Recibe la ruta real (sin accesos directos).
  def permitted?(file)
    return false unless file.to_s.start_with?("#{@root}/")

    name = relative(file)
    listed?(name, file.extname) && !name.match?(FORBIDDEN) && file.file? && file.size <= FILE_MAX
  end

  def listed?(name, type)
    FILES.include?(name) || (TYPES.include?(type) && name.start_with?(*FOLDERS.map { |folder| "#{folder}/" }))
  end

  def files(folder)
    inside = folder.to_s.strip.delete_suffix('/')
    listed = FOLDERS.flat_map { |name| Dir.glob("#{name}/**/*", base: @root) } + FILES
    listed.select! { |name| name.start_with?("#{inside}/") || name == inside } if inside.present?
    listed.lazy.filter_map { |name| real(name) }.select { |file| permitted?(file) }
  end

  def real(name)
    @root.join(name).realpath
  rescue SystemCallError
    nil
  end

  def matches_in(path, needle)
    path.each_line.with_index(1).filter_map do |line, number|
      next unless line.scrub.downcase.include?(needle)

      { archivo: relative(path), linea: number, texto: Support::Investigator::Redactor.code(line.scrub.strip.truncate(LINE_MAX)) }
    end
  end
end

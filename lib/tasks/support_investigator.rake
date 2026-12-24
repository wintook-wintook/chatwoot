namespace :support do
  namespace :investigator do
    desc 'Crea el rol de solo lectura del investigador de soporte y revisa que no pueda leer ninguna tabla real'
    task setup: :environment do
      problems = Support::Investigator::Database.setup!
      abort("El investigador NO está listo: #{problems.join('; ')}") if problems.any?
      puts 'El investigador está listo: rol de solo lectura creado y sin acceso a las tablas reales.'
    end
  end
end

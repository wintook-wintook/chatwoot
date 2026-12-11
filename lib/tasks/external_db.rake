# frozen_string_literal: true

# Tablero de control (BI0, 2026-12-11): las contraseñas de las conexiones al sistema administrativo se guardan cifradas.
# Las que se guardaron antes en texto plano se cifran con esto (una vez, al desplegar). Se puede correr de nuevo.
namespace :external_db do
  desc 'Cifra las contraseñas de las conexiones al sistema administrativo que siguen en texto plano'
  task encrypt_passwords: :environment do
    done = 0
    ExternalDbConnection.find_each do |connection|
      next if connection.password_encrypted?

      encrypted = ExternalDbConnection.new(password: connection.password)[:password]
      connection.update_column(:password, encrypted) # rubocop:disable Rails/SkipsModelValidations
      done += 1
    end
    puts "Contraseñas cifradas: #{done}"
  end
end

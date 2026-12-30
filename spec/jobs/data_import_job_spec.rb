require 'rails_helper'

RSpec.describe DataImportJob do
  subject(:job) { described_class.perform_later(data_import) }

  let!(:data_import) { create(:data_import) }

  describe 'enqueueing the job' do
    it 'queues the job on the low priority queue' do
      expect { job }.to have_enqueued_job(described_class)
        .with(data_import)
        .on_queue('low')
    end
  end

  describe 'retrying the job' do
    context 'when ActiveStorage::FileNotFoundError is raised' do
      before do
        allow(data_import.import_file).to receive(:download).and_raise(ActiveStorage::FileNotFoundError)
      end

      it 'retries the job' do
        expect do
          described_class.perform_now(data_import)
        end.to have_enqueued_job(described_class).at_least(1).times
      end
    end
  end

  describe 'importing data' do
    context 'when the data is valid' do
      it 'imports data into the account' do
        csv_length = CSV.parse(data_import.import_file.download, headers: true).length

        described_class.perform_now(data_import)
        expect(data_import.account.contacts.count).to eq(csv_length)
        expect(data_import.reload.total_records).to eq(csv_length)
        expect(data_import.reload.processed_records).to eq(csv_length)
        contact = Contact.find_by(phone_number: '+918080808080')
        expect(contact).to be_truthy
        expect(contact['additional_attributes']['company']).to eq('My Company Name')
      end
    end

    context 'when the data contains errors' do
      it 'imports erroneous data into the account, skipping invalid records' do
        # Last record is invalid because of duplicate email
        invalid_data = [
          %w[id first_name last_name email phone_number],
          ['1', 'Clarice', 'Uzzell', 'cuzzell0@mozilla.org', '+918484848484'],
          ['2', 'Marieann', 'Creegan', 'mcreegan1@cornell.edu', '+918484848485'],
          ['3', 'Nancey', 'Windibank', 'cuzzell0@mozilla.org', '+91848484848']
        ]

        invalid_data_import = create(:data_import, import_file: generate_csv_file(invalid_data))
        csv_data = CSV.parse(invalid_data_import.import_file.download, headers: true)
        csv_length = csv_data.length

        described_class.perform_now(invalid_data_import)
        expect(invalid_data_import.account.contacts.count).to eq(csv_length - 1)
        expect(invalid_data_import.reload.total_records).to eq(csv_length)
        expect(invalid_data_import.reload.processed_records).to eq(csv_length)
      end

      it 'will preserve emojis' do
        data_import = create(:data_import,
                             import_file: Rack::Test::UploadedFile.new(Rails.root.join('spec/fixtures/data_import/with_emoji.csv'),
                                                                       'text/csv'))
        csv_data = CSV.parse(data_import.import_file.download, headers: true)
        csv_length = csv_data.length

        described_class.perform_now(data_import)
        expect(data_import.account.contacts.count).to eq(csv_length)

        expect(data_import.account.contacts.first.name).to eq('T 🏠 🔥 Test')
      end

      it 'will not throw error for non utf-8 characters' do
        invalid_data_import = create(:data_import,
                                     import_file: Rack::Test::UploadedFile.new(Rails.root.join('spec/fixtures/data_import/invalid_bytes.csv'),
                                                                               'text/csv'))
        csv_data = CSV.parse(invalid_data_import.import_file.download, headers: true)
        csv_length = csv_data.length

        described_class.perform_now(invalid_data_import)
        expect(invalid_data_import.account.contacts.count).to eq(csv_length)

        expect(invalid_data_import.account.contacts.first.name).to eq(csv_data[0]['name'].encode('UTF-8', 'binary', invalid: :replace,
                                                                                                                    undef: :replace, replace: ''))
      end
    end

    # proyecto@importar_contactos — el CSV de rechazados se armaba con el archivo crudo (binario): con acentos
    # en encabezados/filas (o BOM de Excel) tronaba con Encoding::CompatibilityError y no se guardaba.
    context 'when rejected rows and headers have accents' do
      def import_with_bytes(bytes)
        file = Tempfile.new(['contactos', '.csv'], binmode: true)
        file.write(bytes)
        file.rewind
        create(:data_import, import_file: Rack::Test::UploadedFile.new(file.path, 'text/csv'))
      end

      let(:bytes) do
        "\xEF\xBB\xBFname,email,ubicación\n" \
        "José Pérez,jose@example.com,Querétaro\n" \
        "Ana Núñez,correo-inválido,León\n".b
      end

      it 'imports the valid row and saves the rejected one in the failed records CSV' do
        data_import = import_with_bytes(bytes)

        described_class.perform_now(data_import)

        expect(data_import.reload).to have_attributes(status: 'completed', processed_records: 1, total_records: 2)
        expect(data_import.account.contacts.pluck(:name)).to eq(['José Pérez'])
        failed = CSV.parse(data_import.failed_records.download.force_encoding('UTF-8'), headers: true)
        expect(failed.headers).to eq(%w[name email ubicación errors])
        expect(failed.first['name']).to eq('Ana Núñez')
      end

      it 'does not depend on the process locale' do
        data_import = import_with_bytes(bytes)
        original = Encoding.default_external
        silence_warnings { Encoding.default_external = Encoding::US_ASCII }

        described_class.perform_now(data_import)

        expect(data_import.reload.failed_records).to be_attached
      ensure
        silence_warnings { Encoding.default_external = original }
      end
    end

    # M0 (docs/dali_terceros_y_correo_plan.md §5): el importador dice la verdad.
    context 'when the file is like people save it' do
      let(:account) { create(:account, locale: 'es') }

      def import(content)
        file = Tempfile.new(['contactos', '.csv'], binmode: true).tap { |item| item.write(content) && item.rewind }
        create(:data_import, account: account, import_file: Rack::Test::UploadedFile.new(file.path, 'text/csv'))
          .tap { |item| described_class.perform_now(item) }.reload
      end

      def reasons(item) = CSV.parse(item.failed_records.download.force_encoding('UTF-8'), headers: true).pluck('errors')

      it 'encabezados en español, punto y coma y teléfonos con espacios' do
        item = import("Nombre;Correo Electrónico;Teléfono;Color\nAna;ana@x.com;+52 (55) 1234-5678;rojo\n;;;\n")
        expect(item).to have_attributes(status: 'completed', total_records: 1, processed_records: 1, updated_records: 0, duplicated_records: 0)
        expect(account.contacts.first).to have_attributes(name: 'Ana', email: 'ana@x.com', phone_number: '+525512345678',
                                                          custom_attributes: { 'Color' => 'rojo' })
      end

      # T-D27: antes quedaba como +5512345678, un número de Brasil.
      it 'a un teléfono sin lada le pone +52 solo si la cuenta es de México' do
        file = "nombre,telefono\nAna,55 1234-5678\nLeo,5587654321\nEva,573001234567\n"
        item = import(file)
        expect(account.contacts.pluck(:phone_number)).to eq(['+573001234567'])
        expect(reasons(item)).to all(match(/falta la lada/))

        create(:inbox, account: account, timezone: 'America/Mexico_City')
        create(:contact, account: account, name: 'Leo WhatsApp', phone_number: '+5215587654321')
        expect(import(file)).to have_attributes(processed_records: 3, updated_records: 2)
        expect(account.contacts.pluck(:phone_number)).to contain_exactly('+573001234567', '+525512345678', '+5215587654321')
      end

      it 'sin zona horaria, el país sale de los contactos que ya tiene' do
        5.times { |i| create(:contact, account: account, phone_number: "+52331234567#{i}") }
        import("nombre,telefono\nAna,5512345678\n")
        expect(account.contacts.find_by(name: 'Ana').phone_number).to eq('+525512345678')
      end

      it 'un atributo propio de la cuenta no se confunde con un campo' do
        create(:custom_attribute_definition, account: account, attribute_model: 'contact_attribute', attribute_key: 'celular')
        import("name,email,celular\nAna,ana@x.com,5512\n")
        expect(account.contacts.first).to have_attributes(phone_number: nil, custom_attributes: { 'celular' => '5512' })
      end

      it 'cuenta aparte nuevos, actualizados, repetidos y rechazados' do
        create(:contact, account: account, email: 'luis@x.com')
        item = import("nombre,correo,telefono\nAna,ana@x.com,\nAna 2,ANA@x.com,\nLuis,luis@x.com,\n" \
                      "Eva,,5.25512E+11\nLeo,leo,\nSin datos,,\nPaz,,12ab\n")
        expect(item).to have_attributes(total_records: 7, processed_records: 3, updated_records: 1, duplicated_records: 1)
        expect(account.contacts.count).to eq(2)
        expect(reasons(item)).to match([/Excel cambió/, /correo está mal/, /No trae correo/, /no es válido/])
        expect(reasons(item).join).not_to include(', ')
      end

      it 'sin nada útil no crea contactos y dice por qué' do
        { "Producto,Precio\nMesa,10\n" => /ninguna columna/, "nombre,correo\n" => /no trae ningún/, '' => /no trae ningún/,
          "PK\x03\x04hoja" => /archivo de Excel/, "name,email\n\"Ana,a@x.com\n" => /comillas/ }.each do |content, reason|
          expect(import(content)).to have_attributes(status: 'failed', processing_errors: match(reason))
        end
        expect(account.contacts).to be_empty
      end

      it 'si truena, queda como fallida y no culpa al archivo' do
        allow(Contact).to receive(:import).and_raise('x')
        expect(import("name,email\nAna,ana@x.com\n")).to have_attributes(status: 'failed', processing_errors: /no es por tu archivo/)
      end
    end

    context 'when the data contains existing records' do
      let(:existing_data) do
        [
          %w[id name email phone_number company],
          ['1', 'Clarice Uzzell', 'cuzzell0@mozilla.org', '918080808080', 'Acmecorp'],
          ['2', 'Marieann Creegan', 'mcreegan1@cornell.edu', '+918080808081', 'Acmecorp'],
          ['3', 'Nancey Windibank', 'nwindibank2@bluehost.com', '+918080808082', 'Acmecorp']
        ]
      end
      let(:existing_data_import) { create(:data_import, import_file: generate_csv_file(existing_data)) }
      let(:csv_data) { CSV.parse(existing_data_import.import_file.download, headers: true) }

      context 'when the existing record has an email in import data' do
        it 'updates the existing record with new data' do
          contact = Contact.create!(email: csv_data[0]['email'], account_id: existing_data_import.account_id)
          expect(contact.reload.phone_number).to be_nil

          csv_length = csv_data.length

          described_class.perform_now(existing_data_import)
          expect(existing_data_import.account.contacts.count).to eq(csv_length)
          contact = Contact.from_email(csv_data[0]['email'])
          expect(contact).to be_present
          expect(contact.phone_number).to eq("+#{csv_data[0]['phone_number']}")
          expect(contact.name).to eq((csv_data[0]['name']).to_s)
          expect(contact.additional_attributes['company']).to eq((csv_data[0]['company']).to_s)
        end
      end

      context 'when the existing record has a phone_number in import data' do
        it 'updates the existing record with new data' do
          contact = Contact.create!(account_id: existing_data_import.account_id, phone_number: csv_data[1]['phone_number'])
          expect(contact.reload.email).to be_nil
          csv_length = csv_data.length

          described_class.perform_now(existing_data_import)
          expect(existing_data_import.account.contacts.count).to eq(csv_length)

          contact = Contact.find_by(phone_number: "+#{csv_data[0]['phone_number']}")
          expect(contact).to be_present
          expect(contact.email).to eq(csv_data[0]['email'])
          expect(contact.name).to eq((csv_data[0]['name']).to_s)
          expect(contact.additional_attributes['company']).to eq((csv_data[0]['company']).to_s)
        end
      end

      context 'when the existing record has both email and phone_number in import data' do
        it 'skips importing the records' do
          phone_contact = Contact.create!(account_id: existing_data_import.account_id, phone_number: csv_data[1]['phone_number'])
          email_contact = Contact.create!(account_id: existing_data_import.account_id, email: csv_data[1]['email'])

          csv_length = csv_data.length

          described_class.perform_now(existing_data_import)
          expect(phone_contact.reload.email).to be_nil
          expect(email_contact.reload.phone_number).to be_nil
          expect(existing_data_import.total_records).to eq(csv_length)
          expect(existing_data_import.processed_records).to eq(csv_length - 1)
        end
      end
    end

    context 'when the CSV file is invalid' do
      let(:invalid_csv_content) do
        "id,name,email,phone_number,company\n1,\"Clarice Uzzell,\"missing_quote,918080808080,Acmecorp\n2,Marieann Creegan,,+918080808081,Acmecorp"
      end

      before do
        allow(data_import.import_file).to receive(:download).and_return(invalid_csv_content)
      end

      it 'does not import any data and handles the MalformedCSVError' do
        expect { described_class.perform_now(data_import) }
          .to change { data_import.reload.status }.from('pending').to('failed')
      end
    end
  end
end

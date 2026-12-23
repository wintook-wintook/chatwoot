# TODO: logic is written tailored to contact import since its the only import available
# let's break this logic and clean this up in future

class DataImportJob < ApplicationJob
  queue_as :low
  retry_on ActiveStorage::FileNotFoundError, wait: 1.minute, attempts: 3

  def perform(data_import)
    @data_import = data_import
    @contact_manager = DataImport::ContactManager.new(@data_import.account)
    begin
      process_import_file
      send_import_notification_to_admin
    rescue CSV::MalformedCSVError => e
      handle_csv_error(e)
    end
  end

  private

  def process_import_file
    @data_import.update!(status: :processing)
    contacts, rejected_contacts = parse_csv_and_build_contacts

    import_contacts(contacts)
    update_data_import_status(contacts.length, rejected_contacts.length)
    save_failed_records_csv(rejected_contacts)
  end

  def parse_csv_and_build_contacts
    contacts = []
    rejected_contacts = []
    csv = CSV.parse(clean_import_data, headers: true)

    csv.each do |row|
      current_contact = @contact_manager.build_contact(row.to_h.with_indifferent_access)
      if current_contact.valid? && alternate_room?(current_contact)
        contacts << current_contact
      else
        append_rejected_contact(row, current_contact, rejected_contacts)
      end
    end

    [contacts, rejected_contacts]
  end

  # Cuentas alternas: hasta 50 contactos; los nuevos que ya no caben se rechazan con el motivo (los que ya existían se
  # actualizan). La validación del contacto no alcanza: se importan juntos.
  def alternate_room?(contact)
    return true unless contact.new_record? && @data_import.account.alternate?

    @alternate_room = Alternates::CONTACT_LIMIT - @data_import.account.contacts.count if @alternate_room.nil?
    if @alternate_room.positive?
      @alternate_room -= 1
      return true
    end
    contact.errors.add(:base, I18n.t('alternates.errors.contacts', limit: Alternates::CONTACT_LIMIT))
    false
  end

  # proyecto@importar_contactos — se lee y limpia una sola vez: el CSV de rechazados usa los mismos encabezados
  # ya en UTF-8 (antes releía el archivo en binario y tronaba con acentos o con el BOM de Excel).
  def clean_import_data
    @clean_import_data ||= begin
      # Ensuring that importing non utf-8 characters will not throw error
      utf8_data = @data_import.import_file.download.force_encoding('UTF-8')

      # Ensure that the data is valid UTF-8, preserving valid characters
      clean_data = utf8_data.valid_encoding? ? utf8_data : utf8_data.encode('UTF-16le', invalid: :replace, replace: '').encode('UTF-8')
      clean_data.delete_prefix("\xEF\xBB\xBF")
    end
  end

  def append_rejected_contact(row, contact, rejected_contacts)
    row['errors'] = contact.errors.full_messages.join(', ')
    rejected_contacts << row
  end

  def import_contacts(contacts)
    # <struct ActiveRecord::Import::Result failed_instances=[], num_inserts=1, ids=[444, 445], results=[]>
    Contact.import(contacts, synchronize: contacts, on_duplicate_key_ignore: true, track_validation_failures: true, validate: true, batch_size: 1000)
  end

  def update_data_import_status(processed_records, rejected_records)
    @data_import.update!(status: :completed, processed_records: processed_records, total_records: processed_records + rejected_records)
  end

  def save_failed_records_csv(rejected_contacts)
    csv_data = generate_csv_data(rejected_contacts)
    return if csv_data.blank?

    @data_import.failed_records.attach(io: StringIO.new(csv_data), filename: "#{Time.zone.today.strftime('%Y%m%d')}_contacts.csv",
                                       content_type: 'text/csv')
    send_import_notification_to_admin
  end

  def generate_csv_data(rejected_contacts)
    headers = CSV.parse(clean_import_data, headers: true).headers
    headers << 'errors'
    return if rejected_contacts.blank?

    CSV.generate(String.new(encoding: Encoding::UTF_8)) do |csv|
      csv << headers
      rejected_contacts.each do |record|
        csv << record
      end
    end
  end

  # Agente de soporte F16: el motivo queda guardado (Support::Checks::Imports lo dice).
  def handle_csv_error(error)
    @data_import.update!(status: :failed, processing_errors: error.message.to_s.truncate(500))
    send_import_failed_notification_to_admin
  end

  def send_import_notification_to_admin
    AdministratorNotifications::ChannelNotificationsMailer.with(account: @data_import.account).contact_import_complete(@data_import).deliver_later
  end

  def send_import_failed_notification_to_admin
    AdministratorNotifications::ChannelNotificationsMailer.with(account: @data_import.account).contact_import_failed.deliver_later
  end
end

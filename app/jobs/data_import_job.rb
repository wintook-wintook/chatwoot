# TODO: logic is written tailored to contact import since its the only import available
# let's break this logic and clean this up in future

class DataImportJob < ApplicationJob
  queue_as :low
  retry_on(ActiveStorage::FileNotFoundError, wait: 1.minute, attempts: 3) do |job, _error|
    job.arguments.first.update!(status: :failed, processing_errors: I18n.t('data_import.unreadable.missing', locale: :es))
  end

  # M0 (docs/dali_terceros_y_correo_plan.md §5): toda falla deja la importación como fallida y con su motivo. Los motivos van
  # en el idioma de la cuenta.
  def perform(data_import)
    @data_import = data_import
    @contact_manager = DataImport::ContactManager.new(@data_import.account)
    I18n.with_locale(@data_import.account.locale.presence || I18n.locale) { import }
  end

  private

  def import
    process_import_file
    send_import_notification_to_admin
  rescue ActiveStorage::FileNotFoundError
    raise
  rescue CSV::MalformedCSVError => e
    fail_import(I18n.t('data_import.unreadable.malformed', line: e.line_number))
  rescue DataImport::Reader::Unreadable => e
    fail_import(e.message)
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: @data_import.account).capture_exception
    fail_import(I18n.t('data_import.unreadable.ours'))
  end

  def process_import_file
    @data_import.update!(status: :processing)
    contacts, rejected_contacts = parse_csv_and_build_contacts

    import_contacts(contacts)
    update_data_import_status(contacts, rejected_contacts.length)
    save_failed_records_csv(rejected_contacts)
  end

  def phone_country = @phone_country ||= DataImport::PhoneCountry.new(@data_import.account)

  def reader = @reader ||= DataImport::Reader.new(@data_import)

  def parse_csv_and_build_contacts
    contacts = []
    rejected_contacts = []
    @seen = Set.new
    @duplicated = 0

    reader.rows.each do |row, values|
      contact, reason = build_contact(values)
      next append_rejected_contact(row, reason, rejected_contacts) if reason

      repeated?(contact) ? @duplicated += 1 : contacts << contact
    end

    [contacts, rejected_contacts]
  end

  # [contacto, nil] o [nil, por qué no entra]
  def build_contact(values)
    reason = DataImport::RowCheck.before(values)
    return [nil, reason] if reason

    if values[:phone_number].present?
      values = values.merge(phone_number: phone_country.complete(values[:phone_number]))
      return [nil, DataImport::RowCheck.text(:phone_no_country)] if values[:phone_number].nil?
    end

    contact = @contact_manager.build_contact(values)
    contact.valid? && alternate_room?(contact) ? [contact, nil] : [nil, DataImport::RowCheck.after(contact)]
  end

  # Venía antes en el mismo archivo (mismo correo, teléfono o identificador): no se crea otro.
  def repeated?(contact)
    keys = [contact.email&.downcase, contact.phone_number, contact.identifier].each_with_index.filter_map { |key, i| [i, key] if key.present? }
    keys.any? { |key| @seen.include?(key) }.tap { @seen.merge(keys) }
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

  def append_rejected_contact(row, reason, rejected_contacts)
    row['errors'] = reason
    rejected_contacts << row
  end

  def import_contacts(contacts)
    @existing = contacts.filter_map(&:id).to_set
    # <struct ActiveRecord::Import::Result failed_instances=[], num_inserts=1, ids=[444, 445], results=[]>
    Contact.import(contacts, synchronize: contacts, on_duplicate_key_ignore: true, track_validation_failures: true, validate: true, batch_size: 1000)
  end

  # processed_records: las filas que se atendieron (nuevas, actualizadas y repetidas).
  def update_data_import_status(contacts, rejected_records)
    processed = contacts.length + @duplicated
    @data_import.update!(status: :completed, processed_records: processed, total_records: processed + rejected_records,
                         updated_records: contacts.count { |contact| @existing.include?(contact.id) }, duplicated_records: @duplicated)
  end

  def save_failed_records_csv(rejected_contacts)
    csv_data = generate_csv_data(rejected_contacts)
    return if csv_data.blank?

    @data_import.failed_records.attach(io: StringIO.new(csv_data), filename: "#{Time.zone.today.strftime('%Y%m%d')}_contacts.csv",
                                       content_type: 'text/csv')
    send_import_notification_to_admin
  end

  def generate_csv_data(rejected_contacts)
    return if rejected_contacts.blank?

    headers = reader.headers | ['errors']

    CSV.generate(String.new(encoding: Encoding::UTF_8)) do |csv|
      csv << headers
      rejected_contacts.each do |record|
        csv << record
      end
    end
  end

  # Agente de soporte F16: el motivo queda guardado (Support::Checks::Imports lo dice).
  def fail_import(reason)
    @data_import.update!(status: :failed, processing_errors: reason.to_s.truncate(500))
    send_import_failed_notification_to_admin
  end

  def send_import_notification_to_admin
    AdministratorNotifications::ChannelNotificationsMailer.with(account: @data_import.account).contact_import_complete(@data_import).deliver_later
  end

  def send_import_failed_notification_to_admin
    AdministratorNotifications::ChannelNotificationsMailer.with(account: @data_import.account).contact_import_failed.deliver_later
  end
end

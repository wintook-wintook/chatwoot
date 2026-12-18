# frozen_string_literal: true

# Portal del cliente (/cliente/:token) — sin usuario: el enlace de la organización (o del
# contacto). Ve sus casos y proyectos y trabaja las tareas que le tocan: empezar,
# comentar, subir archivo y completar (ClientTasks::Recorder). Quien firma se elige de
# los contactos de la organización y se recuerda en este navegador.
class Public::ClientPortalsController < PublicController
  layout 'public_document'

  before_action :set_link
  around_action :use_account_locale

  ACTIONS = %w[start comment attach finish].freeze

  def show
    @people = @link.people.limit(300).to_a
    @person = current_person
    @snapshot = ClientPortal::Snapshot.new(@link)
    @link.update_column(:last_used_at, Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  def person
    contact = @link.people.find_by(id: params[:contact_id])
    cookies.signed[cookie_key] = { value: contact.id, expires: 1.year, httponly: true } if contact
    redirect_to public_client_portal_path(params[:token])
  end

  # Ajustes › Portales — «Nueva solicitud»: el cliente identificado abre un caso de un tipo público.
  def request_case
    type = request_type
    return redirect_with(I18n.t('client_portal.errors.who')) if needs_person?
    return redirect_with(I18n.t('client_portal.request.missing')) if type.nil? || params[:title].to_s.strip.blank?

    ticket = create_request(type)
    flash[:client_portal_notice] = I18n.t('client_portal.request.created', folio: ticket.folio)
    redirect_to "#{public_client_portal_path(params[:token])}#casos"
  end

  # Plan-Servicio-Taller-Equipos T6 — reporta la lectura del medidor de uno de sus equipos (sirve para los
  # mantenimientos por uso).
  def reading
    asset = ClientPortal::Snapshot.new(@link).meter_assets.find { |a| a.id == params[:asset_id].to_i }
    value = params[:value].to_s.delete(',').strip
    save_reading(asset, value) if asset && value.match?(/\A\d+(\.\d+)?\z/)
    redirect_to "#{public_client_portal_path(params[:token])}#equipos"
  end

  # Plan-Organizador-Sectores F2 · C-PAGO-CLI — «Ya pagué»: sube su comprobante y le avisa al responsable.
  def payment
    payment = ClientPortal::Snapshot.new(@link).payments.find { |p| p.id == params[:payment_id].to_i }
    return redirect_payment unless payment
    return redirect_payment(I18n.t('client_portal.errors.who')) if needs_person?

    payment.report!(file: params[:file], contact: current_person, note: params[:content])
    flash[:client_portal_notice] = I18n.t('client_payments.portal.sent')
    redirect_payment
  rescue ArgumentError => e
    redirect_payment(e.message)
  end

  # Expediente del cliente (2026-12-10) — «Mis documentos»: sube un archivo a su expediente. Desde 2026-12-11 va
  # directo al Google Drive de la empresa (ClientFiles::Upload); sin Drive conectado no se ofrece.
  def document
    return redirect_documents(I18n.t('client_portal.errors.who')) if needs_person?
    return redirect_documents(too_big_message) if body_too_big?

    ClientFiles::Portal.upload(@link, current_person, params[:file])
    flash[:client_portal_notice] = I18n.t('client_files.portal.sent')
    redirect_documents
  rescue ArgumentError => e
    redirect_documents(e.message)
  end

  # Un documento suyo que está en el Drive de la empresa: lo bajamos de Google y se lo pasamos (él no tiene acceso a
  # ese Drive). Docs y Sheets de Google se exportan (PDF / Excel).
  def document_file
    doc = ClientFiles::Portal.for(@link).find(params[:file_id])
    return redirect_to(doc.external_url, allow_other_host: true) unless doc.drive? && doc.external_id && @link.account.drive_connection

    body, type, exported = GoogleDrive::Client.new(@link.account.drive_connection).download(doc.external_id, doc.mime_type)
    name = exported ? "#{File.basename(doc.name, '.*')}#{Rack::Mime::MIME_TYPES.invert[type] || '.pdf'}" : doc.name
    send_data body, filename: name, type: type, disposition: 'attachment'
  rescue GoogleDrive::Client::Error
    redirect_documents(I18n.t('client_files.errors.drive_download'))
  end

  def task
    task = CaseTask.client_facing.where(case_ticket_id: @link.cases.select(:id)).find(params[:task_id])
    return redirect_back_to(task, I18n.t('client_portal.errors.who')) if needs_person?

    run(task)
    redirect_back_to(task)
  rescue ClientTasks::Recorder::Error => e
    redirect_back_to(task, e.message)
  end

  private

  def run(task)
    recorder = ClientTasks::Recorder.new(task, contact: current_person)
    case params[:do].to_s
    when 'start' then recorder.start
    when 'comment' then recorder.comment(params[:content])
    when 'attach' then recorder.attach(params[:file], params[:content])
    when 'finish' then recorder.finish(params[:content])
    end
  end

  def request_type = ClientPortal::Snapshot.new(@link).request_types.find { |t| t.id == params[:case_type_id].to_i }

  def create_request(type)
    contact = current_person || @link.people.first
    ticket = Cases::OrchestratorService.new(account: @account, contact: contact).create_for_manual(
      case_type_id: type.id, title: params[:title].to_s.strip.first(200), description: params[:description].to_s.strip.first(4000).presence
    )
    ticket.update_columns(origin: CaseTicket.origins[:web]) # rubocop:disable Rails/SkipsModelValidations
    ticket
  end

  def redirect_with(error)
    flash[:client_portal_error] = error
    redirect_to "#{public_client_portal_path(params[:token])}#solicitud"
  end

  def save_reading(asset, value)
    reading = EquipmentReading.create!(account: @account, customer_asset: asset, value: value, read_at: Time.current, source: 'portal')
    return unless reading.lower_than_previous?

    flash[:client_portal_error] = I18n.t('workshop.errors.lower_reading', value: value, previous: reading.previous.value.to_s)
  end

  def redirect_payment(error = nil)
    flash[:client_portal_error] = error if error
    redirect_to "#{public_client_portal_path(params[:token])}#pagos"
  end

  def body_too_big? = request.content_length.to_i > UploadRules.max_bytes(:document) + 1.megabyte

  def too_big_message
    I18n.t('upload_rules.too_big', mb: (request.content_length.to_f / 1.megabyte).round(1), max: UploadRules.max_mb(:document))
  end

  def redirect_documents(error = nil)
    flash[:client_portal_error] = error if error
    redirect_to "#{public_client_portal_path(params[:token])}#documentos"
  end

  def redirect_back_to(task, error = nil)
    flash[:client_portal_error] = error if error
    redirect_to "#{public_client_portal_path(params[:token])}#t#{task.id}"
  end

  def set_link
    @link = ClientPortalLink.active.includes(:account, :organization, :contact).find_by!(token: params[:token])
    @account = @link.account
  end

  def current_person
    return @link.contact if @link.contact_id

    id = cookies.signed[cookie_key]
    id && @link.people.find_by(id: id)
  end

  def needs_person?
    @link.organization_id.present? && current_person.nil? && @link.people.exists?
  end

  def cookie_key
    "client_portal_#{@link.id}"
  end

  def use_account_locale(&)
    I18n.with_locale(@account.locale.presence || I18n.default_locale, &)
  end
end

# frozen_string_literal: true

# Campaña con Vendedor IA — «Imágenes y archivos de esta campaña» (la foto del producto, el flyer del evento…). Van en
# ai_agent_attachments ligados a la campaña, con su regla:
#   rules { about     de qué es (el vendedor no ve la imagen: solo esto)
#           first     desde el primer envío (va con el toque 1) · interest  cuando muestre interés · ask cuando lo pida ·
#           confirm cuando confirme (Invitar) }
# Los generales (catálogo, presentación de la empresa) siguen en el vendedor. No van por toque: la apertura y los
# toques en WhatsApp salen como plantilla (la imagen va en su encabezado).
#
#   GET    motor2_campaigns/:motor2_campaign_id/files
#   POST   motor2_campaigns/:motor2_campaign_id/files          { file, about } (multipart) | { catalog_item_id } (Ofrecer:
#          la foto del producto del Catálogo, sin volver a subirla; va «cuando muestre interés»)
#   PATCH  motor2_campaigns/:motor2_campaign_id/files/:id      { rules } | { file } (multipart: «Reemplazar archivo»)
#   DELETE motor2_campaigns/:motor2_campaign_id/files/:id
#   POST   motor2_campaigns/:motor2_campaign_id/files/:id/read  Ofrecer: «Leer el flyer con IA» → { flyer } (no guarda)
class Api::V1::Accounts::Motor2Campaigns::FilesController < Api::V1::Accounts::BaseController
  MAX_FILES = 10
  FLAGS = %w[first interest ask confirm].freeze
  MAX_EMAIL_FILES = 30 # los de los correos (TrackingCampaigns::EmailFiles) cuentan aparte

  # Sin esto Rails copia el cuerpo JSON en params[:file] (por el nombre del controlador) y guardar la descripción o
  # «cuándo va» se confundía con «Reemplazar archivo» (500: «Could not find or build blob»).
  wrap_parameters false

  before_action :set_campaign
  before_action :set_file, only: %i[update destroy read]

  def index = render(json: { files: @campaign.files.order(:id).map { |f| file_json(f) } })

  def create
    return render_error("Una campaña lleva hasta #{limit} archivos.") if full?
    return product_photo if params[:catalog_item_id].present?
    return render_error('Elige un archivo.') if params[:file].blank?

    file = new_file
    return render_error(file.errors.full_messages.to_sentence) unless file.save

    render json: file_json(file), status: :created
  end

  def update
    return replace_file if uploaded_file?

    changes = rules(params.require(:rules).permit(:about, :first, :interest, :ask, :confirm).to_h)
    @file.update!(rules: @file.rules.to_h.slice('email').merge(changes))
    render json: file_json(@file)
  end

  def destroy
    @file.destroy!
    head :ok
  end

  def read
    result = TrackingCampaigns::FlyerReader.new(@campaign).call(@file)
    result[:error] ? render_error(result[:error]) : render(json: result)
  end

  private

  def set_campaign
    @campaign = Current.account.tracking_campaigns.real.where(engine: '2').find(params[:motor2_campaign_id])
  end

  def set_file = @file = @campaign.files.find(params[:id])

  def for_email? = ActiveModel::Type::Boolean.new.cast(params[:email]) || false

  def limit = for_email? ? MAX_EMAIL_FILES : MAX_FILES

  def full?
    talk = @campaign.files.for_talk.count
    (for_email? ? @campaign.files.count - talk : talk) >= limit
  end

  def new_file
    moments = rules(params.permit(:about, :first, :interest, :ask, :confirm).to_h)
    moments['email'] = true if for_email?
    file = @campaign.files.new(account: Current.account, name: unique_name(params[:file].original_filename), rules: moments)
    file.file.attach(params[:file])
    file
  end

  # La foto del producto (Ofrecer): el mismo archivo del Catálogo; si ya está, no se repite.
  def product_photo
    item = Current.account.catalog_items.find(params[:catalog_item_id])
    return render_error('Ese producto no tiene foto.') unless item.image.attached?

    existing = @campaign.files.joins(file_attachment: :blob).find_by(active_storage_blobs: { id: item.image.blob.id })
    return render(json: file_json(existing)) if existing

    file = photo_file(item)
    file.save ? render(json: file_json(file), status: :created) : render_error(file.errors.full_messages.to_sentence)
  end

  def photo_file(item)
    file = @campaign.files.new(account: Current.account, name: unique_name(item.name),
                               rules: rules('about' => "Foto de #{item.name}", 'interest' => true))
    file.file.attach(item.image.blob)
    file
  end

  # «Reemplazar archivo»: otro archivo en el mismo lugar; su descripción y cuándo va se quedan.
  def replace_file
    @file.file.attach(params[:file])
    @file.save ? render(json: file_json(@file.reload)) : render_error(@file.errors.full_messages.to_sentence)
  end

  def uploaded_file? = params[:file].respond_to?(:original_filename)

  def render_error(message) = render(json: { error: message }, status: :unprocessable_entity)

  def rules(raw)
    { 'about' => raw['about'].to_s.squish.first(300) }.merge(FLAGS.index_with { |flag| ActiveModel::Type::Boolean.new.cast(raw[flag]) || false })
  end

  # «Promo Noviembre.jpg» → «promo-noviembre» (sin repetir dentro de la campaña).
  def unique_name(filename)
    base = File.basename(filename.to_s, '.*').parameterize.first(50).presence || 'archivo'
    taken = @campaign.files.pluck(:name).map(&:downcase)
    name = base
    n = 1
    name = "#{base}-#{n += 1}" while taken.include?(name.downcase)
    name
  end

  def file_json(file)
    blob = file.file.attached? ? file.file : nil
    { id: file.id, name: file.name, rules: file.rules, filename: blob&.filename.to_s, content_type: blob&.content_type,
      byte_size: blob&.byte_size, url: blob ? url_for(blob) : nil, image: blob&.content_type.to_s.start_with?('image/') }
  end
end

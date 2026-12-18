# frozen_string_literal: true

# Catálogos › Firmas de correo. Las ven y escogen quienes arman campañas; el área Campañas manda (AccessAreaGuard).
#   GET    email_signatures            → { payload: [{ id, name, principal, layout, color, data, image_url, banner_url, html, campaigns }],
#                                          logo_url, company }
#   POST   email_signatures            (multipart: name, layout, color, principal, data (JSON), image, banner)
#   PATCH  email_signatures/:id        igual; remove_image / remove_banner quitan la imagen
#   DELETE email_signatures/:id        en uso: 409 con { campaigns } si no llega replacement ('none' o el id de otra)
#   POST   email_signatures/:id/duplicate
#   POST   email_signatures/preview    lo que está en pantalla, sin guardar → { html } (id, para sus imágenes ya guardadas;
#                                      image_data / banner_data: las que se acaban de escoger)
class Api::V1::Accounts::EmailSignaturesController < Api::V1::Accounts::BaseController
  before_action :set_signature, only: %i[update destroy duplicate]

  DATA_URL = %r{\Adata:image/(?:png|jpeg|gif);base64,[A-Za-z0-9+/=]+\z}

  def index
    render json: { payload: signatures.ordered.with_attached_image.with_attached_banner.map { |s| signature_json(s) },
                   logo_url: Current.account.brand_logo_url, company: Current.account.name }
  end

  def create
    signature = signatures.new(created_by: current_user)
    save(signature, :created)
  end

  def update = save(@signature, :ok)

  def destroy
    used = @signature.campaigns.to_a
    other = signatures.where.not(id: @signature.id).find_by(id: params[:replacement])
    return render(json: { campaigns: used.map(&:name) }, status: :conflict) if used.any? && other.nil? && params[:replacement] != 'none'

    EmailSignature.transaction do
      EmailSignatures::Campaign.replace!(@signature, other)
      @signature.destroy!
    end
    head :no_content
  end

  def duplicate
    copy = signatures.new(@signature.slice(:layout, :color, :data).merge(name: copy_name, created_by: current_user))
    copy.image.attach(@signature.image.blob) if @signature.image.attached?
    copy.banner.attach(@signature.banner.blob) if @signature.banner.attached?
    copy.save ? render(json: signature_json(copy), status: :created) : render_errors(copy)
  end

  def preview
    signature = signatures.find_by(id: params[:id]) || signatures.new(name: 'Vista previa')
    signature.assign_attributes(attributes)
    signature.validate # acomoda los datos como al guardarla; los errores salen al guardar
    render json: { html: EmailSignatures::Html.new(shown(signature), pictures: pictures).render }
  end

  private

  def signatures = Current.account.email_signatures

  def set_signature = @signature = signatures.find(params[:id])

  def save(signature, status)
    signature.assign_attributes(attributes)
    %i[image banner].each { |key| change_file(signature.public_send(key), key) }
    signature.save ? render(json: signature_json(signature.reload), status: status) : render_errors(signature)
  end

  # La imagen nueva, o quitar la que tiene.
  def change_file(file, key)
    return file.attach(params[key]) if params[key].respond_to?(:original_filename)

    file.purge_later if flag(:"remove_#{key}") && file.attached?
  end

  # data llega como JSON (multipart no manda objetos).
  def attributes
    raw = params[:data].is_a?(String) ? JSON.parse(params[:data]) : params[:data]&.to_unsafe_h
    { name: params[:name], layout: params[:layout], color: params[:color], data: raw }.compact
                                                                                      .merge(flag(:principal) ? { principal: true } : {})
  rescue JSON::ParserError
    {}
  end

  def flag(key) = ActiveModel::Type::Boolean.new.cast(params[key]) || false

  # La vista previa sin la imagen que se acaba de quitar.
  def shown(signature)
    signature.image = nil if flag(:remove_image)
    signature.banner = nil if flag(:remove_banner)
    signature
  end

  def pictures
    { image: params[:image_data], banner: params[:banner_data] }.select { |_, value| value.to_s.match?(DATA_URL) }
  end

  def copy_name
    base = "#{@signature.name.first(68)} (copia"
    (1..).lazy.map { |n| n == 1 ? "#{base})" : "#{base} #{n})" }.find { |name| signatures.where('lower(name) = ?', name.downcase).none? }
  end

  def render_errors(record) = render(json: { error: record.errors.full_messages.to_sentence }, status: :unprocessable_entity)

  def signature_json(signature)
    signature.slice(:id, :name, :principal, :layout, :color, :data)
             .merge(image_url: file_url(signature.image), banner_url: file_url(signature.banner),
                    html: EmailSignatures::Html.new(signature).render, campaigns: signature.campaigns.pluck(:name))
  end

  def file_url(file) = file.attached? ? rails_blob_path(file, only_path: true) : nil
end

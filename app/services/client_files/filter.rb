# frozen_string_literal: true

# Expediente del cliente — los filtros de la pestaña «Archivos»: categoría (none = sin clasificar), origen, quién lo
# mandó y parte del nombre.
module ClientFiles::Filter
  module_function

  def call(files, params)
    files = by_category(files, params[:category_id]) if params[:category_id].present?
    files = files.where(source: params[:source]) if ClientFile::SOURCES.include?(params[:source])
    files = files.where(direction: params[:direction]) if ClientFile::DIRECTIONS.include?(params[:direction])
    files = by_name(files, params[:q]) if params[:q].present?
    files
  end

  def by_category(files, category_id) = files.where(category_id: category_id == 'none' ? nil : category_id)

  def by_name(files, text) = files.where('client_files.name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(text.to_s.strip)}%")

  # «Guardar en el expediente» desde un mensaje: todos sus archivos, aunque no hubieran entrado solos (un audio). Si
  # alguno se había quitado, regresa.
  def from_message(message, category_id: nil)
    attrs = { category_id: category_id.presence&.to_i }
    files = message.attachments.filter_map do |attachment|
      ClientFiles::Indexer.new(attachment.file.attachment, force: true, attrs: attrs).call if attachment.file.attached?
    end
    files.each { |file| file.update!(hidden_at: nil) if file.hidden_at }
  end
end

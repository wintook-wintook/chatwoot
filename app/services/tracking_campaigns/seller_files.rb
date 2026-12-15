# frozen_string_literal: true

# Campaña con Vendedor IA — al crear una campaña nueva, sus «Imágenes y archivos» empiezan con los que tiene el
# «Vendedor de campaña» de Agentes listos (con su regla: de qué es, desde el primer envío, cuando muestre interés,
# cuando lo pida, al confirmar). La campaña arma su propio agente (campaign_owned) y solo ve los suyos
# (ContactTrackings::AttemptFiles.scope_for), por eso se copian. Es el mismo archivo guardado (sin subirlo otra vez)
# y no se repite si ya está (por nombre o por archivo). «Duplicar» no pasa por aquí: copia los de la campaña.
# Los de «En el toque N» del agente no tienen equivalente en la campaña (sus archivos no van por toque): van con su
# descripción y lo demás de su regla.
#
#   TrackingCampaigns::SellerFiles.copy!(campaign) → cuántos copió
#   TrackingCampaigns::SellerFiles.create(account, user, params) → lo de Motor2Form#save (Motor2CampaignsController#create)
class TrackingCampaigns::SellerFiles
  FLAGS = %w[first interest ask confirm].freeze
  MAX_FILES = 10

  def self.copy!(campaign) = new(campaign).copy!

  # Crea la campaña (Motor2Form) y le copia los archivos. → { campaign: } | { error: }
  def self.create(account, user, params)
    result = TrackingCampaigns::Motor2Form.new(account, user, params).save
    copy!(result[:campaign]) if result[:campaign]
    result
  end

  def initialize(campaign)
    @campaign = campaign
    @seller = TrackingCampaigns::CampaignAgent.ready_seller(campaign.account)
  end

  def copy!
    return 0 if @seller.nil? || !@campaign.motor2?
    return 0 if @campaign.brief.to_h['kind'] == 'communicate' # no tiene la pestaña donde se ven

    rules = @seller.file_rules.to_h
    @seller.ai_agent_attachments.order(:id).count { |attachment| copy_one(attachment, rules[attachment.name].to_h) }
  end

  private

  def copy_one(attachment, rule)
    return false unless attachment.file.attached?
    return false if @campaign.files.count >= MAX_FILES || taken?(attachment)

    copy = @campaign.files.new(account: @campaign.account, name: attachment.name, rules: campaign_rule(rule))
    copy.file.attach(attachment.file.blob)
    copy.save
  rescue StandardError => e
    Rails.logger.warn("[SellerFiles] campaña #{@campaign.id}, #{attachment.name}: #{e.message}")
    false
  end

  def taken?(attachment)
    files = @campaign.files
    files.exists?(['LOWER(name) = ?', attachment.name.downcase]) ||
      files.joins(file_attachment: :blob).exists?(active_storage_blobs: { id: attachment.file.blob.id })
  end

  def campaign_rule(rule)
    { 'about' => rule['about'].to_s.squish.first(300) }
      .merge(FLAGS.index_with { |flag| ActiveModel::Type::Boolean.new.cast(rule[flag]) || false })
  end
end

# frozen_string_literal: true

# Campaña Conseguir prospectos — dijo que le interesa y dejó de contestar las preguntas (2026-12-17): a las WAIT de su
# último mensaje se pasa a una persona con lo que alcanzó a decir. Sin esto, las preguntas harían perder a quien antes se
# pasaba de inmediato. Antes le salió el primer recordatorio (2 h, Motor2::FollowUp). Lo corre
# TrackingCampaigns::HandoffSweepJob cada 10 min.
class TrackingCampaigns::QuietLeads
  WAIT = 3.hours
  LOOKBACK = 7.days
  # En pausa no: ya lo atiende una persona. Con salida («esta vez no», la baja), tampoco.
  ATTENDING = %w[active pending scheduled].freeze
  SUMMARY = 'Le interesa; dejó de contestar las preguntas.'

  def self.call(now = Time.current)
    new(now).call
  end

  def initialize(now)
    @now = now
  end

  def call
    scope.find_each do |tracking|
      pass(tracking) if quiet?(tracking)
    rescue StandardError => e
      Rails.logger.error("[QuietLeads] tracking ##{tracking.id}: #{e.class}: #{e.message}")
    end
  end

  private

  def scope
    ContactTracking.where("motor2_state->>'lead' = 'asking'").where(interested_at: (@now - LOOKBACK)..)
                   .where(status: ATTENDING, outcome: nil).where.not(conversation_id: nil)
                   .includes(:conversation, :tracking_template, :tracking_campaign)
  end

  def quiet?(tracking)
    last = tracking.conversation.messages.incoming.maximum(:created_at)
    last.present? && last <= @now - WAIT
  end

  def pass(tracking)
    outcomes = TrackingCampaigns::EmailChoiceAnswers.outcomes(tracking)
    outcomes.quiet_lead(SUMMARY) if outcomes.respond_to?(:quiet_lead)
  end
end

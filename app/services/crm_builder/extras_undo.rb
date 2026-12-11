# frozen_string_literal: true

# Plan-Constructor-CRM (2026-12-09) — «Deshacer» de las piezas de catálogo y del ejemplo (CrmBuilder::Extras): lo que ya
# se usó no se borra (se desactiva si se puede; si no, se queda y se avisa).
module CrmBuilder::ExtrasUndo
  PIECES = CrmBuilder::ExtraPieces::PIECES

  module_function

  def undo!(account, extras, example, report)
    extras.to_h.each do |key, ids|
      piece = PIECES[key]
      piece[:model].where(account_id: account.id, id: ids).find_each do |record|
        name = piece[:name].call(record_row(key, record))
        undo_record(record, "#{piece[:word].downcase} «#{name}»", report)
      end
    end
    undo_example(account, example.to_h, report)
  end

  def record_row(key, record)
    case key
    when 'labels' then record.title
    when 'teams', 'file_categories' then record.name
    when 'canned_responses' then { 'question' => record.short_code }
    when 'contact_fields' then { 'name' => record.attribute_display_name }
    when 'obligation_types' then record.preset
    else { 'name' => record.name }
    end
  end

  def undo_record(record, text, report)
    ActiveRecord::Base.transaction(requires_new: true) { destroy_created(record) }
    report['undone'] << text
  rescue ActiveRecord::ActiveRecordError
    if record.has_attribute?(:active)
      record.reload.update_columns(active: false) # rubocop:disable Rails/SkipsModelValidations
      report['kept'] << "#{text} (ya se usó: se desactivó)"
    else
      report['kept'] << "#{text} (ya se usó: se quedó)"
    end
  end

  # Una campaña se borra solo si sigue en borrador (con el agente que le creó); si ya se lanzó, falla y se queda.
  def destroy_created(record)
    if record.is_a?(TrackingCampaign)
      raise ActiveRecord::ActiveRecordError, 'lanzada' unless record.status == 'saved' && record.entries.none?

      agent = record.tracking_template
      record.destroy!
      agent&.update!(attending: false, archived_at: Time.current) if agent&.campaign_owned?
    else
      record.destroy!
    end
  end

  def undo_example(account, example, report)
    return if example.blank?

    account.case_tickets.where(id: example['case_id']).find_each(&:destroy!)
    ContactDeletionGuard.bypass { account.contacts.where(id: example['contact_id']).find_each(&:destroy!) } # su caso ya se borró
    account.organizations.where(id: example['organization_id']).find_each(&:destroy!)
    report['undone'] << "el ejemplo «#{CrmBuilder::Extras::EXAMPLE_CONTACT}»"
  rescue ActiveRecord::ActiveRecordError
    report['kept'] << "el ejemplo «#{CrmBuilder::Extras::EXAMPLE_CONTACT}» (bórralo a mano en Contactos)"
  end
end

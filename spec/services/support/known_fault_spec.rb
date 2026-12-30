require 'rails_helper'

# docs/dali_fallas_conocidas_plan.md K1: reconocer la misma falla nuestra aunque su línea se mueva, y no confundirla con otra.
RSpec.describe Support::KnownFault do
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let!(:admin) { create(:user, account: kontrolya, role: :administrator, email: 'soporte@kontrolya.test') }
  let(:acme) { create(:account, name: 'Acme') }
  let(:beta) { create(:account, name: 'Beta') }

  around { |example| I18n.with_locale(:es) { example.run } }

  before do
    settings = { case_type_id: CaseType.ensure_defaults_for(kontrolya).first.id, requester_id: admin.id }
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { default_locale: 'es', allowed_locales: %w[es], community: { case: settings } })
  end

  def error(frame, klass: 'NoMethodError', message: "undefined method 'strip' for nil", **attrs)
    SupportInternalError.create!({ account: acme, source: 'agent_2', error_class: klass, message: message, frames: [frame].compact,
                                   fingerprint: SecureRandom.hex(16), first_at: 1.hour.ago, last_at: 1.hour.ago }.merge(attrs))
  end

  def person(company) = create(:user, account: company, name: 'Pedro', email: "pedro#{SecureRandom.hex(4)}@acme.test")
  def signature(...) = Support::FaultSignature.of(error(...))

  # Una empresa levanta un caso y el investigador comprueba que es ese error.
  def proven(company, row, line: row.frames.first[/\A\S+/])
    session = SupportSession.open!(account: company, user: person(company), problem: 'no contesta')
    ticket = Support::Escalation.new(session).raise!
    investigation = SupportInvestigation.create!(account: company, case_ticket: ticket, requested_by: admin)
    Support::CodeFault.new(investigation, line: line, cause: 'Falta un dato.', error: row).report!
  end

  def screen_fault(company, place)
    session = SupportSession.open!(account: company, user: person(company), problem: 'no me deja guardar')
    found = Support::Finding.new(code: "system.server_error.#{place}", status: 'fail', title: 'Falla')
    session.record!(Support::Report.new(check: 'system', findings: [found]))
    Support::Escalation.new(session).automatic!
  end

  describe Support::FaultSignature do
    it 'la misma con otra línea, en un bloque o con las comillas de otra versión de Ruby' do
      expect(signature('app/services/x.rb:12 call')).to eq('NoMethodError|app/services/x.rb|call|strip')
      ['app/services/x.rb:40 block in call', 'app/services/x.rb:9 block (2 levels) in call', 'app/services/x.rb:9 rescue in block in call',
       'app/services/x.rb:9 X::Y#call'].each do |frame|
        expect(signature(frame, message: "undefined method `strip' for nil:NilClass")).to eq('NoMethodError|app/services/x.rb|call|strip'), frame
      end
    end

    it 'otra si cambia el error, el método, el archivo o lo que faltó' do
      all = [signature('app/services/x.rb:12 call'), signature('app/services/x.rb:12 other'), signature('app/services/y.rb:12 call'),
             signature('app/services/x.rb:12 call', message: "undefined method 'map' for nil"),
             signature('app/services/x.rb:12 call', klass: 'KeyError', message: 'key not found: :a'),
             signature('app/services/x.rb:12 call', klass: 'NameError', message: "undefined local variable or method 'foo' for main")]
      expect(all.compact.uniq.size).to eq(6)
    end

    it 'sin firma si no se sabe dónde fue o no es nuestro' do
      expect(signature(nil)).to be_nil
      expect(signature('app/services/x.rb:12')).to be_nil
      expect(signature('app/services/x.rb:12 call', klass: 'OpenAI HTTP 401', message: nil)).to be_nil
      expect(signature('app/services/x.rb:12 call', klass: 'Net::ReadTimeout', message: 'x')).to be_nil
      expect(described_class.of(nil)).to be_nil
    end
  end

  it 'la misma falla en otra empresa y con la línea movida cae en el mismo caso; otra del mismo método, no' do
    fault = proven(acme, error('app/services/x.rb:12 call'))
    expect(proven(beta, error('app/services/x.rb:31 call'))).to eq(fault)
    expect(Support::SystemFault.affected(fault.reload).pluck('account_id')).to eq([acme.id, beta.id])
    expect(fault.metadata.dig('support_fault', 'signatures').size).to eq(1)
    expect(proven(beta, error('app/services/x.rb:12 call', message: "undefined method 'map' for nil"))).not_to eq(fault)
  end

  it 'sin error guardado solo cuenta la línea exacta; un caso de antes, sin firma, se reconoce por su línea' do
    fault = proven(acme, nil, line: 'app/services/x.rb:12')
    expect(proven(beta, nil, line: 'app/services/x.rb:13')).not_to eq(fault)
    expect(proven(beta, error('app/services/x.rb:12 call'))).to eq(fault)
    expect(proven(beta, error('app/services/x.rb:50 call'))).to eq(fault)
  end

  it 'un error del servidor: el mismo desde dos pantallas es un caso; dos distintos en la misma pantalla no dan firma' do
    %w[contacts#show contacts#index].each { |place| error('app/models/contact.rb:9 label', source: 'screen', place: place) }
    fault = screen_fault(acme, 'contacts.show')
    expect(screen_fault(acme, 'contacts.index')).to eq(fault)
    expect(proven(beta, error('app/models/contact.rb:11 label'))).to eq(fault)

    error('app/models/a.rb:9 a', source: 'screen', place: 'labels#index')
    error('app/models/b.rb:9 b', source: 'screen', place: 'labels#index')
    expect(screen_fault(acme, 'labels.index').metadata['support_fault']).not_to have_key('signatures')
  end

  it 'en qué va: registrada, confirmada, corregida (30 días) y después desconocida; un caso solo cerrado no se da por corregido' do
    fault = proven(acme, error('app/services/x.rb:12 call'))
    find = -> { described_class.find(signature: 'NoMethodError|app/services/x.rb|call|strip') }
    change = ->(**meta) { fault.reload.update!(metadata: fault.metadata.deep_merge('support_fault' => meta.stringify_keys)) }

    expect(find.call).to have_attributes(ticket: fault, state: 'registered')
    change.call(confirmed_at: 1.day.ago.iso8601)
    expect(find.call.state).to eq('confirmed')
    fault.reload.update!(status: :closed)
    expect(find.call).to be_nil
    change.call(fixed_at: 2.days.ago.iso8601)
    expect(find.call).to have_attributes(state: 'fixed', fixed_at: be_within(1.minute).of(2.days.ago))
    change.call(fixed_at: 31.days.ago.iso8601)
    expect(find.call).to be_nil
  end

  it 'corregida y cerrada: lo que se comprueba de antes se suma sin reabrir; lo de después la reabre' do
    fault = proven(acme, error('app/services/x.rb:12 call'))
    fault.reload.update!(status: :closed, metadata: fault.metadata.deep_merge('support_fault' => { 'fixed_at' => 30.minutes.ago.iso8601 }))
    expect(proven(beta, error('app/services/x.rb:12 call', account: beta))).to eq(fault)
    expect(fault.reload.status).to eq('closed')
    gamma = create(:account, name: 'Gamma')
    expect(proven(gamma, error('app/services/x.rb:12 call', account: gamma, last_at: 1.minute.ago))).to eq(fault)
    expect(fault.reload.status).to eq('in_progress')
  end

  it 'sin nada con qué reconocerla, o sin el portal de Dali, no hay falla conocida' do
    proven(acme, error('app/services/x.rb:12 call'))
    expect(described_class.find).to be_nil
    expect(described_class.find(key: 'system.queue')).to be_nil
    Portal.delete_all
    expect(described_class.find(signature: 'NoMethodError|app/services/x.rb|call|strip')).to be_nil
  end
end

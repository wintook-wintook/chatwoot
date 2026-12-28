require 'rails_helper'

# docs/soporte_eficiente_plan.md F8: cotizaciones, contratos, portal del cliente, Google Drive y visitas de campo.
RSpec.describe 'Reglas de soporte de F8' do # rubocop:disable RSpec/DescribeClass
  let(:account) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Sofía Ruiz') }
  let(:contact) { create(:contact, account: account, name: 'Mario Peña') }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

  def member(role, name: 'Luis Vega')
    create(:user, account: account, role: :agent, name: name).tap do |user|
      account.account_users.find_by(user: user).update!(access_role: AccessRole.for_account(account).find { |item| item.key == role })
    end
  end

  def check(klass, user = admin, **)
    grant = Access::Grant.for(account.account_users.find_by(user: user))
    "Support::Checks::Rules::#{klass}".constantize.new(account: account, user: user, grant: grant).call(**)
  end

  def codes(klass, user = admin, **) = check(klass, user, **).findings.map { |item| item.code.sub(/\Arules\.\w+\./, '') }

  describe 'cotizaciones' do
    let(:quote) { account.quotes.create!(contact: contact, assignee: admin) }

    before do
      allow(Quotes::Pdf).to receive(:available?).and_return(true)
      quote.items.create!(account: account, description: 'Servicio', quantity: 1, unit_price: 100, position: 0)
    end

    def deliver(**)
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                       content: "Tu cotización: https://x.mx/cotizacion/#{quote.public_token}", **)
    end

    it 'en borrador: sin conversación no se puede mandar; con ella, dice que falta mandarla' do
      expect(codes('Quotes', quote: quote.folio)).to eq(%w[no_conversation])
      conversation
      expect(codes('Quotes', quote: quote.folio.downcase)).to eq(%w[draft])
      expect(codes('Quotes', customer: 'mario')).to eq(%w[draft])
    end

    it 'fuera de las 24 horas avisa que la liga no va a llegar' do
      conversation
      allow_any_instance_of(Conversation).to receive(:can_reply?).and_return(false) # rubocop:disable RSpec/AnyInstance
      expect(codes('Quotes', quote: quote.folio)).to eq(%w[draft window_closed])
    end

    it 'enviada: el motivo del proveedor, sin PDF, vencida, vista y marcada a mano' do
      quote.update!(status: :sent)
      conversation
      expect(codes('Quotes', quote: quote.folio)).to eq(%w[sent_elsewhere])

      deliver(status: :delivered)
      quote.update_columns(valid_until: 2.days.ago.to_date, viewed_at: 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations
      expect(codes('Quotes', quote: quote.folio)).to eq(%w[expired viewed message_ok sent_without_pdf])

      deliver(status: :failed, content_attributes: { external_error: '131047: Re-engagement message' })
      failed = check('Quotes', quote: quote.folio).findings.find { |item| item.detail.to_s.include?('no salió') }
      expect(failed).to have_attributes(status: 'fail')
      expect(failed.detail).to include(quote.folio)
      expect(codes('Quotes', quote: quote.folio)).not_to include('sent_without_pdf')
    end

    it 'prueba el PDF solo si se queja del PDF, y no lo guarda' do
      pdf = instance_double(Quotes::Pdf, render: '%PDF')
      allow(Quotes::Pdf).to receive(:new).and_return(pdf)
      codes('Quotes', quote: quote.folio)
      expect(pdf).not_to have_received(:render)

      expect { expect(codes('Quotes', quote: quote.folio, about: 'no sale el PDF')).to include('pdf_ok') }.not_to change(ActiveStorage::Blob, :count)
      allow(pdf).to receive(:render).and_raise(Quotes::Pdf::Error, 'wkhtmltopdf: x')
      expect(codes('Quotes', quote: quote.folio, about: 'no sale el PDF')).to include('pdf_failed')
      allow(Quotes::Pdf).to receive(:available?).and_return(false)
      expect(codes('Quotes', quote: quote.folio)).to include('pdf_off')
    end

    it 'cerrada no se edita; el precio fijo lo cambia quien tiene permiso' do
      seller = member('seller')
      item = account.catalog_items.create!(name: 'Minisplit', price: 100)
      quote.update!(status: :won, assignee: seller)
      quote.items.first.update!(catalog_item: item)
      expect(codes('Quotes', seller, quote: quote.folio, about: 'no me deja cambiar el precio')).to include('closed', 'fixed_price')
      expect(codes('Quotes', quote: quote.folio, about: 'no me deja cambiar el precio')).not_to include('fixed_price')
    end

    it 'con solo lo suyo, la de otra persona no se encuentra ni se cuenta' do
      seller = member('seller')
      expect { check('Quotes', seller, quote: quote.folio) }.to raise_error(ArgumentError, /entre las que ves/)
      expect(codes('Quotes', seller)).to eq(%w[none])
      expect(codes('Quotes')).to eq(%w[overview])
    end
  end

  describe 'contratos' do
    let(:type) { account.contract_types.create!(name: 'Póliza') }

    before { allow_any_instance_of(Kontrolya::Capabilities).to receive(:on?).and_return(true) } # rubocop:disable RSpec/AnyInstance

    def contract(**attrs)
      @contract ||= account.contracts.create!(contact: contact, contract_type: type, title: 'Póliza anual', price: 100,
                                              starts_on: Date.current, term_months: 12, **attrs)
    end

    def ending(date, **attrs)
      contract.update_columns(ends_on: date, next_charge_on: 1.month.from_now, **attrs) # rubocop:disable Rails/SkipsModelValidations
      codes('Contracts', contract: 'póliza')
    end

    it 'sin plazo, todavía no toca, ya toca, terminó y suspendido' do
      contract
      expect(codes('Contracts', customer: 'Mario')).to eq(%w[not_yet])
      expect(ending(20.days.from_now.to_date)).to eq(%w[pending_notice])
      expect(ending(2.days.ago.to_date, auto_renew: true)).to eq(%w[term_over])
      expect(ending(2.days.ago.to_date, auto_renew: false)).to eq(%w[ended])
      expect(ending(nil, term_months: nil)).to eq(%w[no_term])
      contract.update_columns(status: 1) # rubocop:disable Rails/SkipsModelValidations
      expect(codes('Contracts', contract: 'póliza')).to eq(%w[stopped])
    end

    it 'ya avisó: a quién y por qué no se mandó la cotización' do
      ends = 20.days.from_now.to_date
      data = { 'ends_on' => ends.iso8601, 'notified' => [60, 30], 'quote_id' => 1, 'sent' => false,
               'send_error' => 'El cliente no tiene conversaciones' }
      admin
      expect(ending(ends, renewal: data)).to eq(%w[noticed quote_not_sent])
      report = check('Contracts', contract: 'póliza')
      expect(report.findings.map { |item| [item.title, item.detail].join(' ') }.join).to include('Sofía Ruiz', 'no tiene conversaciones')
      expect(ending(ends, renewal: data.merge('sent' => true, 'sent_at' => Time.current.iso8601))).to eq(%w[noticed quote_sent])
      expect(ending(ends, renewal: { 'ends_on' => '2020-01-01', 'notified' => [60] })).to eq(%w[pending_notice])
    end

    it 'con solo lo suyo no ve el de un cliente ajeno' do
      contract
      expect { check('Contracts', member('seller'), contract: 'Póliza') }.to raise_error(ArgumentError, /No encontré/)
    end
  end

  describe 'portal del cliente' do
    let(:organization) { account.organizations.create!(name: 'Acme') }

    it 'sin enlace, desactivado, renovado y sin abrir' do
      organization
      expect(codes('ClientPortal', customer: 'acme')).to eq(%w[no_link])
      contact.update!(organization: organization)
      link = ClientPortalLink.for!(account: account, organization: organization)
      expect(codes('ClientPortal', customer: 'Acme')).to eq(%w[never_used cases])
      expect(codes('ClientPortal', customer: 'Mario Peña')).to eq(%w[never_used cases]) # por el de su organización
      link.renew!
      report = check('ClientPortal', customer: 'Acme')
      expect(report.problem_codes).to include('rules.client_portal.renewed')
      expect(report.to_h.to_s).not_to include(ClientPortalLink.active.last.token)
      ClientPortalLink.active.last.update!(active: false)
      expect(codes('ClientPortal', customer: 'Acme')).to eq(%w[link_off])
    end

    it 'lo que ve según de qué se queja: cotizaciones y documentos' do
      ClientPortalLink.for!(account: account, contact: contact).update!(last_used_at: 1.day.ago)
      account.quotes.create!(contact: contact)
      report = check('ClientPortal', customer: 'Mario Peña', about: 'no ve sus cotizaciones')
      expect(report.findings.last).to have_attributes(status: 'warn', detail: include('1 en borrador'))
      CaseSetting.for_account(account).update!(client_portal: { 'quotes' => false })
      expect(codes('ClientPortal', customer: 'Mario Peña', about: 'no ve sus cotizaciones')).to include('quotes_off')

      account.client_files.create!(contact: contact, source: 'link', direction: 'team', storage: 'link', external_url: 'https://x.mx/a',
                                   name: 'Contrato', occurred_at: Time.current)
      documents = check('ClientPortal', customer: 'Mario Peña', about: 'no ve sus documentos')
      expect(documents.problem_codes).to include('rules.drive.off', 'rules.client_portal.documents')
    end

    it 'un cliente de otra empresa no se encuentra' do
      create(:account).organizations.create!(name: 'Ajena')
      expect { check('ClientPortal', customer: 'Ajena') }.to raise_error(ArgumentError, /No encontré/)
    end
  end

  describe 'google drive' do
    let(:connection) do
      DriveConnection.create!(account: account, google_email: 'archivo@empresa.com', folders: { 'root' => 'r1' },
                              tokens: { 'access_token' => 'a', 'refresh_token' => 'r', 'expires_at' => 1.hour.from_now.iso8601 })
    end
    let(:folder) { %r{\Ahttps://www\.googleapis\.com/drive/v3/files/r1} }

    it 'sin conectar, vencida, carpeta borrada o en la papelera, y sana' do
      expect(codes('Drive')).to eq(%w[off])
      connection
      stub_request(:get, folder).to_return(status: 200, body: { id: 'r1', trashed: false }.to_json, headers: { 'Content-Type' => 'application/json' })
      expect(codes('Drive')).to eq(%w[connected])
      stub_request(:get, folder).to_return(status: 200, body: { id: 'r1', trashed: true }.to_json, headers: { 'Content-Type' => 'application/json' })
      expect(codes('Drive')).to eq(%w[connected folder_gone])
      stub_request(:get, folder).to_return(status: 404)
      expect(codes('Drive')).to eq(%w[connected folder_gone])
      stub_request(:get, folder).to_timeout
      expect(codes('Drive')).to eq(%w[no_answer])

      connection.update!(tokens: connection.tokens.merge('expires_at' => 1.hour.ago.iso8601))
      stub_request(:post, GoogleDrive::Client::TOKEN_URL).to_return(status: 400)
      expect(codes('Drive')).to eq(%w[expired])
    end

    it 'un archivo: está, se quitó o nunca se agregó' do
      file = account.client_files.create!(contact: contact, source: 'link', direction: 'team', storage: 'link', external_url: 'https://x.mx/a',
                                          name: 'Contrato 2026.pdf', occurred_at: Time.current)
      expect(codes('Drive', file_name: 'contrato')).to eq(%w[off file_found])
      expect(codes('Drive', member('seller'), file_name: 'contrato')).to eq(%w[off file_missing])
      file.update!(hidden_at: Time.current)
      expect(codes('Drive', file_name: 'contrato')).to eq(%w[off file_removed])
      expect(codes('Drive', file_name: 'factura')).to eq(%w[off file_missing])
    end
  end

  describe 'visitas de campo' do
    let(:technician) { member('technician', name: 'Pedro Luna') }
    let(:type) { account.case_types.create!(name: 'Orden', case_class: :work_order) }
    let(:order) { CaseTicket.create!(account: account, title: 'Instalar', contact: contact, case_type: type) }

    def visit(starts_at)
      order.case_meetings.create!(account: account, title: 'Visita', organizer: technician, starts_at: starts_at, ends_at: starts_at + 1.hour)
    end

    it 'sin técnico ni visita; con técnico sin su contacto; ya mandada' do
      expect(codes('Field', ticket: order.id.to_s)).to eq(%w[no_technician no_visit])
      order.update!(assignee: technician)
      visit(1.day.from_now)
      expect(codes('Field', ticket: order.id.to_s)).to eq(%w[no_contact scheduled])

      phone = create(:contact, account: account)
      account.account_users.find_by(user: technician).update!(agent_contact: phone)
      expect(check('Field', ticket: order.id.to_s).findings.first.title).to include('no tiene ninguna conversación')
      own = create(:conversation, account: account, inbox: inbox, contact: phone)
      expect(codes('Field', ticket: order.id.to_s)).to eq(%w[not_notified scheduled])
      create(:message, account: account, inbox: inbox, conversation: own, message_type: :outgoing, status: :read,
                       content: "Ábrela aquí: https://x.mx/app/accounts/#{account.id}/campo/visita/#{order.id}")
      expect(codes('Field', ticket: order.id.to_s)).to eq(%w[message_ok scheduled])
    end

    it 'no es en campo, falta para terminar, rol sin Servicio, cancelada y un caso que no es orden' do
      order.update!(assignee: member('technician', name: 'Ana Gil'), on_site: false)
      type.update!(field_settings: { 'require_photos' => true })
      visit(1.day.from_now)
      expect(codes('Field', ticket: order.id.to_s)).to eq(%w[no_contact scheduled not_on_site cannot_finish])

      account.account_users.find_by(user: order.assignee).access_role.update!(areas: { 'service' => 'none', 'sales' => 'none' })
      expect(codes('Field', ticket: order.id.to_s)).to include('no_access')
      order.update_columns(status: CaseTicket.statuses[:cancelled]) # rubocop:disable Rails/SkipsModelValidations
      expect(codes('Field', ticket: order.id.to_s)).to eq(%w[closed])
      expect(codes('Field', ticket: CaseTicket.create!(account: account, title: 'Duda', contact: contact).id.to_s)).to eq(%w[not_order])
    end

    it 'un técnico: sus visitas de hoy; las de otro, solo quien reparte' do
      technician
      expect(codes('Field', person: 'Pedro')).to eq(%w[person_today no_contact])
      expect(codes('Field', technician, person: 'Pedro')).to eq(%w[person_today no_contact])
      expect { check('Field', technician, person: 'Sofía') }.to raise_error(ArgumentError, /Solo quien reparte/)
      expect(codes('Field')).to eq(%w[none])
    end
  end
end

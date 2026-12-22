require 'rails_helper'

# docs/agente_soporte_plan.md F1 (D10): probar los datos sin guardar.
RSpec.describe Support::Checks::TryRecord do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:grant) { instance_double(Access::Grant, allowed?: true, writable?: true, own?: false, user_id: user.id) }
  let!(:juan) { create(:contact, account: account, name: 'Juan Pérez', email: 'juan@cliente.com') }

  before { allow(grant).to receive(:contacts) { |scope| scope } }

  def try(kind = 'contact', **attrs) = described_class.new(account: account, user: user, grant: grant).call(kind: kind, attrs: attrs)

  it 'dice por qué no se guardaría y quién ya tiene ese correo, sin guardar nada' do
    report = nil
    expect { report = try(email: 'JUAN@cliente.com', phone_number: '5512345678') }.not_to change(Contact, :count)

    codes = report.findings.map(&:code)
    expect(codes).to contain_exactly('screen.contacts.create.email_taken', 'screen.contacts.create.phone_number_invalid')
    taken = report.findings.find { |finding| finding.code.end_with?('email_taken') }
    expect(taken.detail).to eq("Lo tiene «Juan Pérez» (##{juan.id}).")
    expect(report.findings.map(&:action).join).to include('+5215512345678')
  end

  it 'no dice el nombre si la persona no puede ver ese contacto' do
    allow(grant).to receive(:contacts, &:none)
    taken = try(email: 'juan@cliente.com').findings.first
    expect(taken.detail).to include('no tienes a la vista')
    expect(taken.detail).not_to include('Juan')
  end

  it 'con datos buenos dice que sí se puede, y al editar prueba sobre el registro' do
    expect(try(email: 'nuevo@cliente.com', phone_number: '+5215512345678').findings.map(&:code)).to eq(['screen.try_record.ok'])

    report = described_class.new(account: account, user: user, grant: grant).call(kind: 'contact', attrs: { email: 'x@' }, id: juan.id)
    expect(report.findings.map(&:code)).to eq(['screen.contacts.update.email_invalid'])
  end

  it 'organizaciones: nombre repetido' do
    Organization.create!(account: account, name: 'Hielos SA')
    allow(grant).to receive(:own?).and_return(false)
    finding = try('organization', name: 'hielos sa').findings.first
    expect(finding.code).to eq('screen.organizations.create.name_taken')
    expect(finding.action).to include('Ya existe una organización')
  end

  it 'primero el permiso: sin escribir en Clientes no prueba nada' do
    allow(grant).to receive(:writable?).and_return(false)
    expect(try(email: 'x@').findings.map(&:code)).to eq(['permission.clients.read_only'])
    allow(grant).to receive(:allowed?).and_return(false)
    expect(try(email: 'x@').findings.map(&:code)).to eq(['permission.clients.no_access'])
  end
end

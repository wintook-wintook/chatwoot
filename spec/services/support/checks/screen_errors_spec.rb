require 'rails_helper'

# docs/agente_soporte_plan.md F1: «lo que te salió en pantalla».
RSpec.describe Support::Checks::ScreenErrors do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:zone) { ActiveSupport::TimeZone['America/Mexico_City'] }

  def event(**attrs)
    SupportErrorEvent.create!({ account: account, user: user, http_method: 'POST', resource: 'contacts', action: 'create',
                                status: 422, reason: 'email_taken', message: 'Correo ya está en uso',
                                fields: [{ 'attribute' => 'email', 'error' => 'taken' }], last_at: Time.current }.merge(attrs))
  end

  it 'dice qué intentaba, qué vio, cuántas veces y qué hacer, con un código estable' do
    event(occurrences: 2, last_at: zone.parse('2026-12-22 10:31'))
    event(resource: 'organizations', reason: 'not_allowed', status: 401, fields: [], message: 'You are not authorized',
          last_at: zone.parse('2026-12-21 09:00'))

    travel_to(zone.parse('2026-12-22 12:00')) do
      report = described_class.new(account: account, user: user, zone: zone).call
      first = report.findings.first

      expect(report.check).to eq('screen')
      expect(first.code).to eq('screen.contacts.create.email_taken')
      expect(first.title).to eq('No se pudo crear el contacto')
      expect(first.detail).to include('Correo ya está en uso', '2 veces', '22/12 a las 10:31')
      expect(first.action).to include('Búscalo con la lupa')
      expect(report.findings.last.action).to include('No tienes permiso')
    end
  end

  it 'un corte de conexión se cuenta como tal, y es una sospecha, no la causa' do
    member = user.account_users.first
    2.times { Support::ErrorEvents.connection_lost(account_user: member, resource: 'portal_chat', outcome: 'answered', seconds_ago: 60) }
    Support::ErrorEvents.connection_lost(account_user: member, resource: 'portal_chat', outcome: 'not_sent')
    finding = described_class.new(account: account, user: user, zone: zone).call.findings.first
    expect(finding).to have_attributes(code: 'screen.portal_chat.create.connection_lost', status: 'warn',
                                       title: 'Se cortó la conexión al preguntar en el chat del Centro de ayuda')
    expect(finding.detail).to match(/no llegó\. · 1 vez.* — .*la respuesta quedó guardada\. · 2 veces/)
    expect(finding.action).to include('no se sabe si fue tu internet')
  end

  it 'solo lo de esa persona y de los días pedidos; sin errores lo dice' do
    event(user: create(:user, account: account))
    event(last_at: 10.days.ago)

    report = described_class.new(account: account, user: user).call(days: 7)
    expect(report.findings.map(&:code)).to eq(['screen.none'])
    expect(report.status).to eq('ok')
  end
end

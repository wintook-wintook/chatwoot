# frozen_string_literal: true

# «Saldo de la póliza» (Plan-Organizador-Sectores F1.2, capacidad :included) — en Atención a clientes, cuando el
# cliente pregunta «¿cuántas horas me quedan?» o «¿cuántas visitas tengo?»:
#   saldo_poliza   lo que incluyen sus contratos activos en este periodo, lo que lleva y lo que le queda
#                  (Contracts::Included). Solo de sus contratos (los suyos o los de su empresa).
# Se prende sola en Atención a clientes cuando la cuenta tiene la capacidad «Lo incluido en la póliza».
class Motor2::Skills::PolicyBalance < Motor2::Skills::Base
  NONE = 'No tiene una póliza con horas, casos o visitas incluidos. No inventes saldos: si pregunta por su contrato, ' \
         'pásalo a una persona.'

  def self.key = 'policy_balance'

  def tools
    [fn('saldo_poliza', 'Cuánto le queda de lo que incluye su póliza o contrato (horas, casos o visitas) en este periodo.', {}, [])]
  end

  def instructions
    '- PÓLIZA: si pregunta cuántas horas, casos o visitas le quedan de su póliza, usa saldo_poliza y contesta solo con lo que regrese.'
  end

  def call(_name, _args)
    return test_result if test?

    contact = @turn.conversation&.contact
    rows = contact ? Contracts::Included.for_customer(config.account, contact.id, contact.organization_id) : []
    return { nota: NONE } if rows.empty?

    result = { polizas: rows.map { |r| { contrato: r[:title], saldo: r[:text], del: r[:from].iso8601, al: r[:to].iso8601 } } }
    @turn.seen << result.to_json
    @turn.evidence << "Póliza: #{result.to_json}"
    result
  end

  private

  def test_result
    { prueba: true, polizas: [{ contrato: 'Póliza de soporte (de ejemplo)', saldo: 'Le quedan 6 de 10 h de su póliza' }] }
  end
end

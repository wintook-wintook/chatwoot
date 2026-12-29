require 'rails_helper'

# G0 (docs/soporte_configuracion_o_codigo_plan.md §4): cada error interno queda con su línea y nunca detiene lo que pasaba.
RSpec.describe Support::InternalErrors do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:here) { 'app/services/support/ejemplo.rb:12 cobrar' }

  # Los topes por hora viven en Redis: cada prueba empieza de cero.
  before do
    counts = Hash.new(0)
    allow(Redis::Alfred).to receive(:incr) { |key| counts[key] += 1 }
  end

  def boom(message = 'se rompió', klass: RuntimeError)
    klass.new(message).tap do |error|
      error.set_backtrace(["/usr/lib/ruby/gems/net/http.rb:9:in `connect'", "#{Rails.root.join('app/services/support/ejemplo.rb')}:12:in `cobrar'",
                           "#{Rails.root.join('app/controllers/concerns/request_exception_handler.rb')}:11:in `handle_with_exception'"])
    end
  end

  def saving(&) = perform_enqueued_jobs(only: Support::RecordInternalErrorJob, &)
  def record(error = boom, **opts) = saving { described_class.record(error, source: 'agent_1', **opts) }

  it 'guarda la línea nuestra, la versión y de quién era el turno' do
    Support::ErrorContext.with(account_id: account.id, conversation_id: conversation.id) do
      Support::ErrorContext.with(message_id: 9, tracking_template_id: 7) { record }
    end

    expect(SupportInternalError.last).to have_attributes(
      account_id: account.id, conversation_id: conversation.id, message_id: 9, tracking_template_id: 7, error_class: 'RuntimeError',
      message: 'se rompió', frames: [here], app_version: GIT_HASH, level: 'error', occurrences: 1
    )
    expect(Support::ErrorContext.current).to eq({})
  end

  it 'el mismo error suma; el de otro turno va aparte' do
    2.times { record(boom, message_id: 1) }
    record(boom, message_id: 2)

    expect(SupportInternalError.order(:message_id).pluck(:message_id, :occurrences)).to eq([[1, 2], [2, 1]])
  end

  it 'un error que pasa por varios puntos cuenta una vez' do
    error = boom
    record(error)
    record(error)
    expect(SupportInternalError.sum(:occurrences)).to eq(1)
  end

  it 'no guarda datos personales, llaves, objetos ni lo que venía en la consulta' do
    record(boom("undefined method `x' for #<Contact id: 1, name: \"Juan Pérez\">"))
    record(boom("Falló con ana@acme.com y sk-abcdefghijklmnopqrstuv \"mi mensaje privado\"\nLINE 1: SELECT 'Juan'", klass: ArgumentError))
    record(boom("unexpected token at 'hola soy Juan'", klass: JSON::ParserError))

    texts = SupportInternalError.order(:id).pluck(:message)
    expect(texts.join(' ')).not_to match(/Juan|ana@|sk-abc|privado|SELECT/)
    expect(texts).to eq(["undefined method `x' for #<Contact>", 'Falló con [correo] y [oculto] "…"', nil])
  end

  it 'el error se lleva su contexto aunque el bloque ya haya terminado' do
    error = boom
    expect { Support::ErrorContext.with(account_id: account.id) { raise error } }.to raise_error(error)
    record(error)
    expect(SupportInternalError.last.account_id).to eq(account.id)
  end

  it 'si no se puede guardar, no truena' do
    allow(Redis::Alfred).to receive(:incr).and_raise(Redis::CannotConnectError)
    expect { described_class.record(boom, source: 'agent_1') }.not_to raise_error

    allow(Redis::Alfred).to receive(:incr).and_return(1)
    allow(SupportInternalError).to receive(:store!).and_raise(ActiveRecord::StatementInvalid)
    expect { record }.not_to raise_error
  end

  it 'el error se queda aunque la transacción del turno se deshaga' do
    ActiveRecord::Base.transaction(requires_new: true) do
      described_class.record(boom, source: 'agent_2')
      raise ActiveRecord::Rollback
    end
    perform_enqueued_jobs(only: Support::RecordInternalErrorJob)
    expect(SupportInternalError.count).to eq(1)
  end

  it 'al llegar al tope por hora deja de encolar' do
    stub_const("#{described_class}::PER_ERROR", 2)
    expect { 5.times { described_class.record(boom, source: 'agent_1') } }.to have_enqueued_job(Support::RecordInternalErrorJob).exactly(2).times
  end

  it 'si la empresa ya no existe, se guarda sin ella' do
    record(boom, account_id: 0)
    expect(SupportInternalError.last.account_id).to be_nil
  end

  describe 'los puntos de captura' do
    it 'trabajos: todo lo que truena en Sidekiq, con su empresa' do
      job = { 'class' => 'Envoltura', 'wrapped' => 'EnvioJob', 'args' => [{ 'arguments' => [{ '_aj_globalid' => conversation.to_global_id.to_s }] }] }
      saving { described_class.from_sidekiq(boom, { job: job }) }
      expect(SupportInternalError.last).to have_attributes(source: 'job', place: 'EnvioJob', account_id: account.id, frames: [here])
    end

    it 'trabajos: no se captura a sí mismo' do
      expect { described_class.from_sidekiq(boom, { job: { 'wrapped' => 'Support::RecordInternalErrorJob' } }) }.not_to have_enqueued_job
    end

    it 'ChatwootExceptionTracker' do
      saving { ChatwootExceptionTracker.new(boom, account: account).capture_exception }
      expect(SupportInternalError.last).to have_attributes(source: 'tracker', account_id: account.id, frames: [here])
    end

    context 'with an agent' do
      let(:template) { create(:tracking_template, account: account, inbox: conversation.inbox) }
      let(:message) do
        create(:message, account: account, inbox: conversation.inbox, conversation: conversation, message_type: :incoming, content: 'hola')
      end

      it 'motor 1.0: el turno termina como siempre y queda la línea con su mensaje' do
        job = ContactTrackingResponseAnalyzerJob.new
        allow(job).to receive(:take_burst).and_return(true)
        allow(job).to receive(:coordinate).and_raise(boom)

        saving { expect { job.perform(message.id) }.not_to raise_error }
        expect(SupportInternalError.last).to have_attributes(source: 'agent_1', level: 'error', message_id: message.id,
                                                             conversation_id: conversation.id, account_id: account.id, frames: [here])
      end

      it 'motor 2.0: una herramienta que truena queda con su nombre, y al modelo le llega lo de siempre' do
        runner = Motor2::Runner.new(Motor2::Config.new(template), state: Motor2::State.new, conversation: conversation)
        skill = instance_double(Motor2::Skills::Knowledge, handles?: true)
        allow(skill).to receive(:call).and_raise(boom)
        runner.instance_variable_set(:@skills, [skill])

        result = nil
        saving { result = runner.send(:tool, 'buscar_en_fuentes', {}) }
        expect(result).to eq(error: 'No se pudo en este momento.')
        expect(SupportInternalError.last).to have_attributes(source: 'agent_2', place: 'buscar_en_fuentes', frames: [here])
      end

      it 'motor 2.0: OpenAI rechaza y queda el código, sin el cuerpo' do
        stub_request(:post, Motor2::Runner::API_URL).to_return(status: 401, body: { error: { message: 'Incorrect API key: sk-xx' } }.to_json)
        runner = Motor2::Runner.new(Motor2::Config.new(template), state: Motor2::State.new, history: [{ role: 'user', content: 'hola' }])
        allow(runner).to receive(:api_key).and_return('llave')

        result = nil
        saving { result = runner.call }
        expect(result.error).to include('El modelo no respondió.')
        expect(SupportInternalError.last).to have_attributes(source: 'agent_2', error_class: 'OpenAI HTTP 401', message: nil, account_id: account.id,
                                                             tracking_template_id: template.id)
      end
    end
  end
end

# frozen_string_literal: true

# Constructor (2026-12-18) — encuestas con preguntas propias («Entrevista de diagnóstico» con sus 19 preguntas). Antes
# solo se prendían plantillas (CrmBuilder::Plan surveys): las preguntas que dictaba el usuario no se guardaban y, si la
# encuesta ya existía, «Construir» no tenía nada que hacer. Ahora:
#   - si no hay una encuesta con ese nombre, se crea;
#   - si ya hay una con ese nombre y sus preguntas son otras, se actualiza (y «Deshacer» le regresa las de antes).
#
#   plano survey_forms: [{ name, questions: [{ text, type open|yesno|choice|rating|nps|ces, options: [], required,
#                                              show_if: { question: 3 (número de la pregunta), answer: 'Sí' | opción,
#                                                         below: 7 (calificaciones) } }] }]
module CrmBuilder::SurveyForms
  KEY = 'survey_forms'
  MAX = 5
  STR = { type: 'string' }.freeze
  QUESTION = { type: 'object', required: %w[text type],
               properties: { text: STR,
                             type: { type: 'string', enum: Surveys::Questions::TYPES,
                                     description: 'open texto · yesno sí/no · choice opciones · rating 1-5 · nps 0-10' },
                             options: { type: 'array', items: STR },
                             show_if: { type: 'object', description: 'Solo si en la pregunta número N contestó…',
                                        properties: { question: { type: 'integer' }, answer: STR } } } }.freeze
  # Para la herramienta actualizar_plano (CrmBuilder::Tools).
  SCHEMA = { type: 'array', description: 'Encuestas o entrevistas con SUS preguntas (lista completa; hasta 25 preguntas). Si ya ' \
                                         'hay una con ese nombre, al construir se le ponen estas preguntas',
             items: { type: 'object', required: %w[name questions],
                      properties: { name: STR, questions: { type: 'array', items: QUESTION } } } }.freeze

  module_function

  def normalize(raw)
    Array(raw).filter_map { |row| clean(row.to_h.stringify_keys) }.uniq { |form| form['name'].downcase }.first(MAX)
  end

  def clean(row)
    name = row['name'].to_s.squish.first(120)
    return if name.blank?

    name = name[0].upcase + name[1..] # «entrevista de diagnóstico» → «Entrevista de diagnóstico»

    rows = Array(row['questions']).each_with_index.map { |q, i| question(q.to_h.stringify_keys, i) }
    questions = Surveys::Questions.normalize(rows)
    questions.any? ? { 'name' => name, 'questions' => questions } : nil
  end

  # El tipo que pidió Dali (o texto libre) y la condición por número de pregunta → la llave de esa pregunta.
  def question(raw, index)
    type = raw['type'].to_s.presence_in(Surveys::Questions::TYPES) || (Array(raw['options']).any? ? 'choice' : 'open')
    show_if = show_if(raw['show_if'].to_h.stringify_keys)
    { 'key' => "q#{index + 1}", 'type' => type, 'text' => raw['text'], 'options' => raw['options'],
      'required' => raw.fetch('required', false) == true, 'show_if' => show_if }.compact
  end

  # La de Dali (por número de pregunta) o la que ya quedó limpia en el plano (por llave): el plano se vuelve a limpiar
  # cada vez que cambia.
  def show_if(rule)
    return rule.slice('key', 'equals', 'below').compact if rule['key'].present?
    return if rule['question'].blank?

    { 'key' => "q#{rule['question'].to_i}", 'equals' => rule['answer'].presence, 'below' => rule['below'].presence }.compact
  end

  # Lo que la cuenta ya tiene: { 'entrevista de diagnóstico' => [preguntas] }.
  def snapshot(account)
    Survey.where(account_id: account.id).pluck(:name, :questions).to_h.transform_keys { |name| name.to_s.downcase }
  end

  def changes(now, plan)
    have = now[KEY].to_h
    Array(plan[KEY]).filter_map do |form|
      before = have[form['name'].downcase]
      next yield(form['name']) if before && same?(before, form['questions'])

      { 'area' => KEY, 'action' => before ? 'update' : 'add', 'name' => form['name'], 'form' => form,
        'label' => label(form, before) }
    end
  end

  def label(form, before)
    count = form['questions'].size
    return "Encuesta «#{form['name']}» con #{count} preguntas" unless before

    "Actualizar la encuesta «#{form['name']}»: #{count} preguntas (antes #{before.size})"
  end

  def same?(before, after)
    signature(before) == signature(after)
  end

  def signature(questions)
    Array(questions).map { |q| [q['type'], q['text'].to_s.downcase.squish, Array(q['options']), q['show_if']] }
  end

  def any?(now, plan) = changes(now, plan) { nil }.any?

  # → { 'created' => [ids], 'before' => { id => preguntas de antes } } para «Deshacer».
  def apply!(account, user, list, result)
    record = { 'created' => [], 'before' => {} }
    list.each do |change|
      save_form!(account, user, change['form'], record)
      result['done'] << change['label']
    rescue ActiveRecord::RecordInvalid => e
      result['skipped'] << "#{change['label']}: #{e.record.errors.full_messages.to_sentence}"
    end
    record
  end

  def save_form!(account, user, form, record)
    survey = Survey.where(account_id: account.id).where('LOWER(name) = ?', form['name'].downcase).first
    unless survey
      return record['created'] << Survey.create!(account: account, name: form['name'], questions: form['questions'],
                                                 created_by: user, active: true).id
    end

    record['before'][survey.id.to_s] = survey.questions
    survey.update!(questions: form['questions'])
  end

  # Lo creado se borra si nadie la ha contestado; lo actualizado regresa a sus preguntas de antes.
  def undo!(account, record, report)
    record = record.to_h
    Survey.where(account_id: account.id, id: record['created']).find_each do |survey|
      if survey.survey_responses.exists?
        report['kept'] << "Encuesta «#{survey.name}» (ya tiene respuestas)"
      else
        survey.destroy!
        report['undone'] << "Encuesta «#{survey.name}»"
      end
    end
    record['before'].to_h.each do |id, questions|
      survey = Survey.find_by(account_id: account.id, id: id)
      next unless survey

      survey.update!(questions: questions)
      report['undone'] << "Preguntas de la encuesta «#{survey.name}»"
    end
  end
end

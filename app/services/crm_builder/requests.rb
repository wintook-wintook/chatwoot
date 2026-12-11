# frozen_string_literal: true

# Plan-Constructor-CRM — las solicitudes (lo que piden y Kontrolya no tiene). «quiero facturar electrónico» y
# «Facturación electrónica» son la misma: comparten una raíz de 5 letras que no es de relleno.
#
#   CrmBuilder::Requests.same?(a, b)        ¿es la misma solicitud?
#   CrmBuilder::Requests.group(entries)     las de todas las cuentas juntas por tema (Súper Administrador)
module CrmBuilder::Requests
  GENERIC = %w[quier desde kontr tambi puedo neces tener siste clien empre plata hacer poder manda quisi].freeze

  module_function

  def same?(one, other) = roots(one).intersect?(roots(other))

  def roots(text) = I18n.transliterate(text.to_s.downcase).scan(/[a-z]{5,}/).map { |word| word[0, 5] }.uniq - GENERIC

  # entries: [{ text:, account_id:, account_name:, at: }] → temas [{ text:, accounts: [[id, name]], count:, last_at:, texts: [] }],
  # el más pedido primero (por número de cuentas).
  def group(entries)
    topics = []
    entries.each do |entry|
      topic = topics.find { |t| t[:roots].intersect?(roots(entry[:text])) }
      topic ||= (topics << { roots: [], texts: [], accounts: {}, last_at: nil }).last
      add(topic, entry)
    end
    topics.map { |t| summary(t) }.sort_by { |t| [-t[:count], t[:text]] }
  end

  def add(topic, entry)
    topic[:roots] |= roots(entry[:text])
    topic[:texts] |= [entry[:text]]
    topic[:accounts][entry[:account_id]] = entry[:account_name]
    topic[:last_at] = [topic[:last_at], entry[:at]].compact.max
  end

  def summary(topic)
    { text: topic[:texts].min_by(&:length), texts: topic[:texts], accounts: topic[:accounts].to_a,
      count: topic[:accounts].size, last_at: topic[:last_at] }
  end
end

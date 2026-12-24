# Investigador de soporte · F6: las tablas y columnas permitidas (config/support/investigator.yml). Lo que no está, no se lee.
module Support::Investigator::Catalog
  PATH = Rails.root.join('config/support/investigator.yml')
  Entry = Struct.new(:name, :about, :columns, :scope, keyword_init: true)
  BY_ACCOUNT = 't.account_id = :account_id'.freeze

  module_function

  def all
    @all ||= YAML.safe_load(PATH.read)['tables'].to_h do |name, data|
      [name, Entry.new(name: name, about: data['about'], columns: data['columns'].freeze, scope: data['scope'] || BY_ACCOUNT).freeze]
    end.freeze
  end

  def fetch(name) = all[name.to_s] || raise(Support::Investigator::Denied, "La tabla «#{name.to_s.first(60)}» no está permitida.")

  def model(name) = ActiveRecord::Base.descendants.find { |klass| klass.table_name == name && klass.base_class? } || name.classify.safe_constantize

  # Los estados se guardan como números; al investigador le llegan con su nombre.
  def enums(name)
    klass = model(name)
    klass.respond_to?(:defined_enums) ? klass.defined_enums : {}
  end
end

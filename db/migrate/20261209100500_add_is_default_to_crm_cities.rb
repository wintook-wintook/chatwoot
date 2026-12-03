# CrmZeus — ABC de ciudades (master2 catalogs/cities): la ciudad predeterminada (ES_DEFAULT), una por cuenta, que se
# propone en las direcciones nuevas.
class AddIsDefaultToCrmCities < ActiveRecord::Migration[7.0]
  def change
    add_column :crm_cities, :is_default, :boolean, null: false, default: false
  end
end

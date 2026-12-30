# M0 (docs/dali_terceros_y_correo_plan.md §5): cuántos ya existían y cuántos venían repetidos en el archivo.
class AddCountsToDataImports < ActiveRecord::Migration[7.0]
  def change
    add_column :data_imports, :updated_records, :integer
    add_column :data_imports, :duplicated_records, :integer
  end
end

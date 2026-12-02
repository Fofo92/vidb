class AddHiddenTvAdviceToRecords < ActiveRecord::Migration[8.1]
  def change
    add_column :records, :tv_acquisition_advice_hidden, :boolean, default: false, null: false
  end
end

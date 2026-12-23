# frozen_string_literal: true

class AddIdentifierToAutomations < ActiveRecord::Migration[8.1]
  def change
    add_column :automations, :identifier, :string
    add_index :automations, :identifier, unique: true
  end
end

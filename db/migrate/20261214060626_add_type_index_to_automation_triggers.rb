# frozen_string_literal: true

class AddTypeIndexToAutomationTriggers < ActiveRecord::Migration[8.1]
  def change
    add_index :automation_triggers, %i[type automation_id]
  end
end

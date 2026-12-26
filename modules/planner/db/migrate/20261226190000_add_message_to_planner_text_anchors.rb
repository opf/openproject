# frozen_string_literal: true

class AddMessageToPlannerTextAnchors < ActiveRecord::Migration[8.1]
  def change
    add_reference :planner_text_anchors, :message, foreign_key: { to_table: :planner_messages, on_delete: :nullify }
  end
end

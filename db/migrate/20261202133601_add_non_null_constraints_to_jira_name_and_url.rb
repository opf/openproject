# frozen_string_literal: true

class AddNonNullConstraintsToJiraNameAndUrl < ActiveRecord::Migration[8.1]
  def change
    up_only do
      execute <<~SQL.squish
        UPDATE jiras SET url = 'https://jira.invalid'
        WHERE url IS NULL OR btrim(url) = ''
      SQL
      execute <<~SQL.squish
        UPDATE jiras SET name = url
        WHERE name IS NULL OR btrim(name) = ''
      SQL
    end

    change_table(:jiras, bulk: true) do |t|
      t.change_null :name, false
      t.change_null :url, false
    end
  end
end

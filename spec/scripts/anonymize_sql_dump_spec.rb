# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
# Copyright (C) 2006-2013 Jean-Philippe Lang
# Copyright (C) 2010-2013 the ChiliProject Team
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License
# as published by the Free Software Foundation; either version 2
# of the License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe "script/anonymize-sql-dump", :aggregate_failures do # rubocop:disable RSpec/DescribeClass
  let(:script) { File.read(File.expand_path("../../script/anonymize-sql-dump", __dir__)) }

  let(:manifest_names) do
    lists = script.scan(/INSERT INTO table_manifest SELECT unnest\(ARRAY\[(.*?)\]\)/m).flatten
    statements = script.scan("INSERT INTO table_manifest").size
    names = lists.flat_map { it.scan(/'([^']+)'/).flatten }
    if names.empty? || lists.size != statements
      raise "Parsed #{lists.size} of #{statements} table_manifest statements; update the parser in this spec"
    end

    names
  end

  it "classifies every database table" do
    unclassified = ActiveRecord::Base.connection.tables - manifest_names

    expect(unclassified).to be_empty, <<~MESSAGE.squish
      No treatment in script/anonymize-sql-dump for: #{unclassified.sort.join(', ')}.
      Add each to the matching table_manifest list there (kept alphabetical): delete for tables that must not
      leave the instance (secrets, credentials, logs, embeddings), prune for rows that belong to a project
      or work package, keep for global configuration. If no migration on this branch creates the table,
      it is a leftover in your test database; run `RAILS_ENV=development rails db:migrate db:test:prepare` instead.
    MESSAGE
  end

  it "lists each table once" do
    duplicates = manifest_names.tally.select { |_, count| count > 1 }.keys

    expect(duplicates).to be_empty
  end
end

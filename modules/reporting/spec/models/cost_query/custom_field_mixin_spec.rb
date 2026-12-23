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

require_relative "../../spec_helper"

RSpec.describe CostQuery::CustomFieldMixin, :reporting_query_helper do
  minimal_query

  let!(:project) { create(:project_with_types) }
  let!(:user) { create(:admin) }

  describe "#default_join_table" do
    let!(:custom_field) do
      create(:wp_custom_field, :string, name: "Robert'); DROP TABLE Students;-- Roberts")
    end

    before do
      CostQuery::Cache.reset!
      CostQuery::Filter::CustomFieldEntries.all
    end

    after do
      CostQuery::Cache.reset!
      CostQuery::Filter::CustomFieldEntries.reset!
    end

    it "uses field.id in the SQL comment and does not include the field name" do
      query.filter custom_field.column_name, operator: "=", value: "test"
      sql = query.sql_statement.to_s

      expect(sql).to include("-- BEGIN Custom Field Join: cf_#{custom_field.id}")
      expect(sql).to include("-- END Custom Field Join: cf_#{custom_field.id}")
      expect(sql).not_to include("DROP TABLE students")
      expect(sql).to include("CAST(value AS varchar)")
    end
  end

  describe "#list_join_table" do
    let(:type) { create(:type) }
    let!(:project) { create(:project, types: [type]) }
    let!(:custom_field) { create(:hierarchy_wp_custom_field, types: [type]) }
    let!(:germany) { create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "Germany") }
    let!(:berlin) { create(:hierarchy_item, parent: germany, label: "Berlin") }
    let!(:other_berlin) do
      create(:hierarchy_item, parent: create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "USA"), label: "Berlin")
    end

    before do
      [berlin, berlin, other_berlin].each do |item|
        work_package = create(:work_package, project:, type:, custom_values: { custom_field.id => item.id.to_s })
        create(:cost_entry, entity: work_package, project:, user:)
      end

      CostQuery::Cache.reset!
      CostQuery::Filter::CustomFieldEntries.all
    end

    after do
      CostQuery::Cache.reset!
      CostQuery::Filter::CustomFieldEntries.reset!
    end

    it "filters by the path of the item" do
      query.filter custom_field.column_name, operator: "=", value: "Germany / Berlin"

      expect(query.result.count).to eq(2)
    end

    context "with a value pointing to an item of another field" do
      let(:other_field) { create(:hierarchy_wp_custom_field) }
      let(:foreign_berlin) do
        create(:hierarchy_item, parent: create(:hierarchy_item, parent: other_field.hierarchy_root, label: "Germany"),
                                label: "Berlin")
      end

      before do
        work_package = create(:work_package, project:, type:, custom_values: { custom_field.id => berlin.id.to_s })
        create(:cost_entry, entity: work_package, project:, user:)
        CustomValue.where(customized: work_package, custom_field:).update_all(value: foreign_berlin.id.to_s)
      end

      it "does not match it" do
        query.filter custom_field.column_name, operator: "=", value: "Germany / Berlin"

        expect(query.result.count).to eq(2)
      end
    end
  end
end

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
require_relative "../../support/custom_field_filter"

RSpec.describe CostQuery, :reporting_query_helper do
  minimal_query

  let!(:project) { create(:project_with_types) }
  let!(:user) { create(:user, member_with_permissions: { project => %i[view_work_packages edit_work_packages] }) }

  def create_work_package_with_entry(entry_type, work_package_params = {}, entry_params = {})
    work_package_params = { project: }.merge!(work_package_params)
    work_package = create(:work_package, work_package_params)
    entry_params = { entity: work_package,
                     project: work_package_params[:project],
                     user: }.merge!(entry_params)
    create(entry_type, entry_params)
    work_package
  end

  describe CostQuery::Filter do
    def create_work_package_with_time_entry(work_package_params = {}, entry_params = {})
      create_work_package_with_entry(:time_entry, work_package_params, entry_params)
    end

    describe ".named" do
      it "finds a registered filter" do
        expect(described_class.named("project_id")).to eq(CostQuery::Filter::ProjectId)
      end

      it "finds a filter that is not selectable" do
        expect(described_class.named("tweek")).to eq(CostQuery::Filter::Tweek)
      end

      it "finds the permission filter by the class name it registers itself with" do
        expect(described_class.named(:PermissionFilter)).to eq(CostQuery::Filter::PermissionFilter)
      end

      it "does not resolve constants outside the registered filters" do
        expect(described_class.named("::Object")).to be_nil
      end
    end

    it "shows all entries when no filter is applied" do
      expect(query.result.count).to eq(Entry.count)
    end

    it "always sets cost_type" do
      query.result.each do |result|
        expect(result["cost_type"]).not_to be_nil
      end
    end

    it "does not fail when grouping by a non-existent column" do
      expect { query.filter(:non_existent_column, value: "something").result }.not_to raise_error
    end

    it "sets activity_id to -1 for cost entries" do
      query.result.each do |result|
        expect(result["activity_id"].to_i).to eq(-1) if result["type"] != "TimeEntry"
      end
    end

    # Test Work Package attributes that are included in of the result set

    [
      [CostQuery::Filter::ProjectId,        "project",      "project_id",      2],
      [CostQuery::Filter::UserId,           "user",         "user_id",         2],
      [CostQuery::Filter::CostTypeId,       "cost_type",    "cost_type_id",    1],
      [CostQuery::Filter::WorkPackageId,    "work_package", "work_package_id", 2],
      [CostQuery::Filter::ActivityId,       "activity",     "activity_id",     1]
    ].each do |filter, object_name, field, expected_count|
      describe filter do
        let!(:non_matching_entry) { create(:cost_entry) }
        let!(:object) { send(object_name) }
        let!(:author) { create(:user, member_with_permissions: { project => %i[view_work_packages edit_work_packages] }) }
        let!(:work_package) do
          create(:work_package,
                 project:,
                 author:)
        end
        let!(:cost_type) { create(:cost_type) }
        let!(:cost_entry) do
          create(:cost_entry,
                 entity: work_package,
                 user:,
                 project:,
                 cost_type:)
        end
        let!(:activity) { create(:time_entry_activity) }
        let!(:time_entry) do
          create(:time_entry,
                 entity: work_package,
                 user:,
                 project:,
                 activity:)
        end

        it "only return entries from the given #{filter}" do
          query.filter field, value: object.id
          query.result.each do |result|
            result_field = field == "work_package_id" ? "entity_id" : field
            expect(result[result_field].to_s).to eq(object.id.to_s)
          end
        end

        it "allows chaining the same filter" do
          query.filter field, value: object.id
          query.filter field, value: object.id
          query.result.each do |result|
            result_field = field == "work_package_id" ? "entity_id" : field
            expect(result[result_field].to_s).to eq(object.id.to_s)
          end
        end

        it "returns no results for excluding filters" do
          query.filter field, value: object.id
          query.filter field, value: object.id + 1
          expect(query.result.count).to eq(0)
        end

        it "computes the correct number of results" do
          query.filter field, value: object.id
          expect(query.result.count).to eq(expected_count)
        end
      end
    end

    # Test author attribute separately as it is not included in the result set

    describe CostQuery::Filter::AuthorId do
      let!(:non_matching_entry) { create(:cost_entry) }
      let!(:author) { create(:user, member_with_permissions: { project => %i[view_work_packages edit_work_packages] }) }
      let!(:work_package) do
        create(:work_package,
               project:,
               author:)
      end
      let!(:cost_type) { create(:cost_type) }
      let!(:cost_entry) do
        create(:cost_entry,
               entity: work_package,
               user:,
               project:,
               cost_type:)
      end
      let!(:activity) { create(:time_entry_activity) }
      let!(:time_entry) do
        create(:time_entry,
               entity: work_package,
               user:,
               project:,
               activity:)
      end

      it "only return entries from the given CostQuery::Filter::AuthorId" do
        query.filter "author_id", value: author.id
        query.result.each do |result|
          work_package_id = result["entity_id"]
          expect(WorkPackage.find(work_package_id).author.id).to eq(author.id)
        end
      end

      it "allows chaining the same filter" do
        query.filter "author_id", value: author.id
        query.filter "author_id", value: author.id
        query.result.each do |result|
          work_package_id = result["entity_id"]
          expect(WorkPackage.find(work_package_id).author.id).to eq(author.id)
        end
      end

      it "returns no results for excluding filters" do
        query.filter "author_id", value: author.id
        query.filter "author_id", value: author.id + 1
        expect(query.result.count).to eq(0)
      end

      it "computes the correct number of results" do
        query.filter "author_id", value: author.id
        expect(query.result.count).to eq(2)
      end
    end

    it "filters spent_on" do
      query.filter :spent_on, operator: "w"
      expect(query.result.count).to eq(Entry.all.count { |e| e.spent_on.cweek == TimeEntry.all.first.spent_on.cweek })
    end

    it "filters created_at" do
      query.filter :created_on, operator: "t"
      # we assume that some of our fixtures set created_at to Time.now
      expect(query.result.count).to eq(Entry.all.count { |e| e.created_at.to_date == Time.zone.today })
    end

    it "filters updated_at" do
      query.filter :updated_on, value: Time.zone.today.years_ago(20), operator: ">d"
      # we assume that our were updated in the last 20 years
      expect(query.result.count).to eq(Entry.all.count { |e| e.updated_at.to_date > Time.zone.today.years_ago(20) })
    end

    it "ignores positive-arity date filters without values" do
      query.filter :updated_on, values: [], operator: ">d"

      expect { query.result }.not_to raise_error
      expect(query.result.count).to eq(Entry.count)
    end

    it "filters user_id" do
      old_user = User.current
      # create non-matching entry
      anonymous = create(:anonymous)
      create_work_package_with_time_entry({}, { user: anonymous })
      # create matching entry
      create_work_package_with_time_entry
      query.filter :user_id, value: user.id, operator: "="
      expect(query.result.count).to eq(1)
    end

    describe "work_package-based filters" do
      def create_work_packages_and_time_entries(entry_count, work_package_params = {}, entry_params = {})
        entry_count.times do
          create_work_package_with_entry(:cost_entry, work_package_params, entry_params)
        end
      end

      def create_matching_object_with_time_entries(factory, work_package_field, entry_count)
        object = create(factory)
        create_work_packages_and_time_entries(entry_count, { work_package_field => object })
        object
      end

      it "filters overridden_costs" do
        query.filter :overridden_costs, operator: "y"
        expect(query.result.count).to eq(Entry.all.count { |e| !e.overridden_costs.nil? })
      end

      it "filters status" do
        matching_status = create(:status, category: "closed")
        create_work_packages_and_time_entries(3, status: matching_status)
        query.filter :status_id, operator: "c"
        expect(query.result.count).to eq(3)
      end

      it "filters types" do
        matching_type = project.enabled_types.first
        create_work_packages_and_time_entries(3, type: matching_type)
        query.filter :type_id, operator: "=", value: matching_type.id
        expect(query.result.count).to eq(3)
      end

      it "filters work_package authors" do
        matching_author = create_matching_object_with_time_entries(:user, :author, 3)
        query.filter :author_id, operator: "=", value: matching_author.id
        expect(query.result.count).to eq(3)
      end

      it "filters priority" do
        matching_priority = create_matching_object_with_time_entries(:priority, :priority, 3)
        query.filter :priority_id, operator: "=", value: matching_priority.id
        expect(query.result.count).to eq(3)
      end

      it "filters assigned to" do
        matching_user = create_matching_object_with_time_entries(:user, :assigned_to, 3)
        query.filter :assigned_to_id, operator: "=", value: matching_user.id
        expect(query.result.count).to eq(3)
      end

      it "filters target version" do
        matching_version = create(:version, project:)
        create_work_packages_and_time_entries(3, version: matching_version)

        query.filter :version_id, operator: "=", value: matching_version.id
        expect(query.result.count).to eq(3)
      end

      it "labels the filter 'Version' while multiple versions is off", with_settings: { work_package_multiple_versions: false } do
        expect(CostQuery::Filter::VersionId.label).to eq("Version")
      end

      # While the feature is off a work package is single-version, so the filter
      # only sees its primary target version (the lowest version id, i.e. what
      # target_versions.first returns).
      it "matches a work package through its primary target version", with_settings: { work_package_multiple_versions: false } do
        primary_version = create(:version, project:)
        secondary_version = create(:version, project:)
        work_package = create_work_package_with_time_entry(version: primary_version)
        work_package.work_package_versions.create!(version: secondary_version, kind: "target")

        query.filter :version_id, operator: "=", value: primary_version.id
        expect(query.result.count).to eq(1)
      end

      it "ignores a non-primary target version while multiple versions is off",
         with_settings: { work_package_multiple_versions: false } do
        primary_version = create(:version, project:)
        secondary_version = create(:version, project:)
        work_package = create_work_package_with_time_entry(version: primary_version)
        work_package.work_package_versions.create!(version: secondary_version, kind: "target")

        query.filter :version_id, operator: "=", value: secondary_version.id
        expect(query.result.count).to eq(0)
      end

      # Off-mode negation runs on the primary-only (one-to-one) join, so the
      # default "is not" operator is already correct without the multi-version
      # NOT EXISTS override.
      it "negates on the primary target version while multiple versions is off",
         with_settings: { work_package_multiple_versions: false } do
        primary_version = create(:version, project:)
        secondary_version = create(:version, project:)
        work_package = create_work_package_with_time_entry(version: primary_version)
        work_package.work_package_versions.create!(version: secondary_version, kind: "target")

        query.filter :version_id, operator: "!", value: [primary_version.id]
        # Its primary version is primary_version, so "is not primary" drops it.
        expect(query.result.count).to eq(0)
      end

      it "keeps a work package when negating a non-primary target version while off",
         with_settings: { work_package_multiple_versions: false } do
        primary_version = create(:version, project:)
        secondary_version = create(:version, project:)
        work_package = create_work_package_with_time_entry(version: primary_version)
        work_package.work_package_versions.create!(version: secondary_version, kind: "target")

        query.filter :version_id, operator: "!", value: [secondary_version.id]
        # Off-mode only sees the primary; "is not secondary" keeps it because its
        # primary version is not the secondary one.
        expect(query.result.count).to eq(1)
      end

      context "with multiple target versions enabled",
              with_settings: { work_package_multiple_versions: true } do
        it "labels the filter 'Target versions'" do
          expect(CostQuery::Filter::VersionId.label).to eq("Target versions")
        end

        it "matches a work package through a non-primary target version" do
          primary_version = create(:version, project:)
          secondary_version = create(:version, project:)
          work_package = create_work_package_with_time_entry(version: primary_version)
          work_package.work_package_versions.create!(version: secondary_version, kind: "target")

          query.filter :version_id, operator: "=", value: secondary_version.id
          expect(query.result.count).to eq(1)
        end

        # OPEN POINT FND-178: cost reports over-count totals when grouping or
        # filtering by a multi-value attribute. The target-version join is
        # one-to-many, so a work package whose target versions both match the
        # filter contributes one row per matching version. This double-count is
        # accepted for now (team decision); the spec pins it so a later "fix"
        # doesn't silently change the total without revisiting FND-178.
        it "counts a work package once per matching target version (FND-178 over-count)" do
          version1 = create(:version, project:)
          version2 = create(:version, project:)
          work_package = create_work_package_with_time_entry(version: version1)
          work_package.work_package_versions.create!(version: version2, kind: "target")

          query.filter :version_id, operator: "=", value: [version1.id, version2.id]
          expect(query.result.count).to eq(2)
        end

        it "excludes a work package that targets the version when filtering 'is not'" do
          version1 = create(:version, project:)
          version2 = create(:version, project:)
          other_version = create(:version, project:)
          multi = create_work_package_with_time_entry(version: version1)
          multi.work_package_versions.create!(version: version2, kind: "target")
          create_work_package_with_time_entry(version: other_version)

          query.filter :version_id, operator: "!", value: [version1.id]
          # `multi` targets version1, so "is not version1" must drop it even
          # though it also targets version2; only the other work package remains.
          expect(query.result.count).to eq(1)
        end
      end

      it "filters subject" do
        matching_work_package = create_work_package_with_time_entry(subject: "matching subject")
        query.filter :subject, operator: "=", value: "matching subject"
        expect(query.result.count).to eq(1)
      end

      it "filters start" do
        start_date = Date.new(2013, 1, 1)
        matching_work_package = create_work_package_with_time_entry(start_date:)
        query.filter :start_date, operator: "=d", value: start_date
        expect(query.result.count).to eq(1)
      end

      it "filters due date" do
        due_date = Date.new(2013, 1, 1)
        matching_work_package = create_work_package_with_time_entry(due_date:)
        query.filter :due_date, operator: "=d", value: due_date
        expect(query.result.count).to eq(1)
      end

      it "raises an error if operator is not supported" do
        expect { query.filter :spent_on, operator: "c" }.to raise_error(ArgumentError)
      end

      describe "category" do
        let(:category1) { create(:category, project:) }
        let(:category2) { create(:category, project:) }

        it "filters category" do
          create_work_packages_and_time_entries(3, category_ids_replacements: [category1.id])
          query.filter :category_id, operator: "=", value: category1.id
          expect(query.result.count).to eq(3)
        end

        it "labels the filter 'Category' while multiple categories is off" do
          expect(CostQuery::Filter::CategoryId.label).to eq("Category")
        end

        it "labels the filter 'Categories' while multiple categories is on",
           with_flag: { work_package_multiple_categories: true },
           with_settings: { work_package_multiple_categories: true } do
          expect(CostQuery::Filter::CategoryId.label).to eq("Categories")
        end

        it "ignores a non-lowest category while multiple categories is off" do
          create_work_package_with_time_entry(category_ids_replacements: [category1.id, category2.id])
          query.filter :category_id, operator: "=", value: category2.id
          expect(query.result.count).to eq(0)
        end

        context "with a work package in several categories",
                with_flag: { work_package_multiple_categories: true },
                with_settings: { work_package_multiple_categories: true } do
          let!(:work_package) do
            create_work_package_with_time_entry(category_ids_replacements: [category1.id, category2.id])
          end
          let!(:other_work_package) { create_work_package_with_time_entry }

          it "matches the work package through any of its categories" do
            query.filter :category_id, operator: "=", value: category2.id
            expect(query.result.count).to eq(1)
          end

          # OPEN POINT FND-178: same accepted over-count as for target versions;
          # revisit FND-178 before changing this total.
          it "counts the work package once per matching category (FND-178 over-count)" do
            query.filter :category_id, operator: "=", value: [category1.id, category2.id]
            expect(query.result.count).to eq(2)
          end

          it "excludes the work package when filtering 'is not' one of its categories" do
            query.filter :category_id, operator: "!", value: [category2.id]
            expect(query.result.count).to eq(1)
          end

          it "matches work packages without a category" do
            query.filter :category_id, operator: "!*"
            expect(query.result.count).to eq(1)
          end
        end
      end
    end

    # filter for specific objects, which can't be null
    [
      CostQuery::Filter::UserId,
      CostQuery::Filter::CostTypeId,
      CostQuery::Filter::AuthorId,
      CostQuery::Filter::ActivityId,
      CostQuery::Filter::PriorityId,
      CostQuery::Filter::TypeId
    ].each do |filter|
      it "only allow default operators for #{filter}" do
        expect(filter.new.available_operators.uniq.sort).to eq(CostQuery::Operator.default_operators.uniq.sort)
      end
    end

    # filter for specific objects, which might be null
    [
      CostQuery::Filter::AssignedToId,
      CostQuery::Filter::CategoryId,
      CostQuery::Filter::VersionId
    ].each do |filter|
      it "only allow default+null operators for #{filter}" do
        expect(filter.new.available_operators.uniq.sort).to eq((CostQuery::Operator.default_operators + CostQuery::Operator.null_operators).sort)
      end
    end

    # filter for specific objects, which can only have the default operator
    [
      CostQuery::Filter::WorkPackageId
    ].each do |filter|
      it "allows custom filters#{filter}" do
        expect(filter.new.available_operators.uniq).to contain_exactly(
          Report::Operator.new("!"),
          CostQuery::Operator.new("!_child_work_packages"),
          Report::Operator.new("="),
          CostQuery::Operator.new("=_child_work_packages")
        )
      end
    end

    # filter for time/date
    [
      CostQuery::Filter::CreatedOn,
      CostQuery::Filter::UpdatedOn,
      CostQuery::Filter::SpentOn,
      CostQuery::Filter::StartDate,
      CostQuery::Filter::DueDate
    ].each do |filter|
      it "only allow time operators for #{filter}" do
        expect(filter.new.available_operators.uniq.sort).to eq(CostQuery::Operator.time_operators.sort)
      end
    end

    describe CostQuery::Filter::CustomFieldEntries do
      let!(:custom_field) do
        cf = create(:work_package_custom_field,
                    name: "My custom field")
        clear_cache
        cf
      end

      let(:custom_field2) do
        build(:work_package_custom_field, name: "Database",
                                          field_format: "list",
                                          possible_values: ["value"])
      end

      after(:all) do
        clear_cache
      end

      def clear_cache
        CostQuery::Cache.reset!
        CostQuery::Filter::CustomFieldEntries.all
      end

      def delete_work_package_custom_field(cf)
        cf.destroy
        clear_cache
      end

      include OpenProject::Reporting::SpecHelper::CustomFieldFilterHelper

      it "creates classes for custom fields that get added after starting the server" do
        custom_field
        expect { filter_class_name_string(custom_field).constantize }.not_to raise_error
      end

      it "removes the custom field classes after it is deleted" do
        custom_field
        class_name = filter_class_name_string(custom_field)
        delete_work_package_custom_field(custom_field)
        expect { filter_class_name_string(custom_field).constantize }.to raise_error NameError
      end

      it "provides the correct available values" do
        custom_field2.save

        clear_cache

        expect(filter_class_name_string(custom_field2).constantize.available_operators.map(&:name))
          .to include(*CostQuery::Operator.null_operators.map(&:name))
      end

      it "includes custom fields classes in CustomFieldEntries.all" do
        custom_field
        expect(described_class.all)
          .to include(filter_class_name_string(custom_field).constantize)
      end

      it "includes custom fields classes in Filter.all" do
        custom_field
        expect(CostQuery::Filter.all)
          .to include(filter_class_name_string(custom_field).constantize)
      end

      def create_searchable_fields_and_values
        searchable_field = create(:work_package_custom_field,
                                  field_format: "text",
                                  name: "Searchable Field")
        2.times do
          work_package = create_work_package_with_entry(:cost_entry)
          create(:work_package_custom_value,
                 custom_field: searchable_field,
                 customized: work_package,
                 value: "125")
        end
        work_package = create_work_package_with_entry(:cost_entry)
        create(:custom_value,
               custom_field: searchable_field,
               value: "non-matching value",
               customized: work_package)
        clear_cache
      end

      it "is usable as filter" do
        create_searchable_fields_and_values
        cf = WorkPackageCustomField.find_by(name: "Searchable Field")
        query.filter cf.column_name, operator: "=", value: "125"
        expect(query.result.count).to eq(2)
      end

      it "is usable as filter #2" do
        create_searchable_fields_and_values
        cf = WorkPackageCustomField.find_by(name: "Searchable Field")
        query.filter cf.column_name, operator: "=", value: "finnlabs"
        expect(query.result.count).to eq(0)
      end
    end
  end
end

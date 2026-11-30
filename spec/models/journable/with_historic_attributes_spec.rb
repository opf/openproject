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

RSpec.describe Journable::WithHistoricAttributes,
               with_ee: %i[baseline_comparison] do
  create_shared_association_defaults_for_work_package_factory

  shared_let(:baseline_time) { "2022-01-01".to_time }
  shared_let(:created_at) { baseline_time - 1.day }

  shared_let(:project) { create(:project) }
  shared_let(:work_package1) do
    create(:work_package,
           subject: "The current work package 1",
           project:,
           journals: {
             created_at => { subject: "The original work package 1" },
             1.day.ago => {}
           })
  end
  shared_let(:work_package2) do
    create(:work_package,
           subject: "The current work package 2",
           project:,
           start_date: created_at - 3.days,
           journals: {
             created_at => { subject: "The original work package 2", start_date: created_at - 5.days },
             1.day.ago => {}
           })
  end
  shared_let(:original_journal_wp1) { work_package1.journals.first }
  shared_let(:current_journal_wp1) { work_package1.last_journal }
  shared_let(:original_journal_wp2) { work_package2.journals.first }
  shared_let(:current_journal_wp2) { work_package2.last_journal }

  let(:user1) do
    create(:user,
           firstname: "user",
           lastname: "1",
           member_with_permissions: { project => %i[view_work_packages view_file_links] })
  end
  let(:build_query) do
    build(:query, user: nil, project: nil).tap do |query|
      query.filters.clear
      query.add_filter "subject", "~", search_term
    end
  end

  let(:timestamps) { [Timestamp.parse("2022-01-01T00:00:00Z"), Timestamp.parse("PT0S")] }
  let(:query) { nil }
  let(:include_only_changed_attributes) { nil }

  current_user { user1 }

  subject { described_class.wrap(work_packages, timestamps:, query:, include_only_changed_attributes:) }

  describe ".wrap" do
    context "with a single work package" do
      let(:work_packages) { work_package1 }

      it "returns a Journable::WithHistoricAttributes instance" do
        expect(subject).to be_a described_class
      end
    end

    context "with an array of work packages" do
      let(:work_packages) { [work_package1, work_package2] }

      it "returns an array of Journable::WithHistoricAttributes instances" do
        expect(subject).to all be_a described_class
      end
    end

    context "with active record relation of work packages" do
      let(:work_packages) { WorkPackage.all }

      it "returns an array of Journable::WithHistoricAttributes instances" do
        expect(subject).to all be_a described_class
      end
    end
  end

  describe "delegation to original object" do
    context "with a single work package" do
      let(:work_packages) { work_package1 }

      it "provides access to the work-package attributes" do
        expect(subject.subject).to eq "The current work package 1"
      end

      describe "when requesting only historic data" do
        let(:timestamps) { [Timestamp.parse("2022-01-01T00:00:00Z")] }

        it "provides access to the historic work-package attributes" do
          expect(subject.subject).to eq "The original work package 1"
        end
      end

      describe "when the work package did not exist yet at the baseline date" do
        let(:timestamps) { [Timestamp.parse("2021-01-01T00:00:00Z"), Timestamp.parse("PT0S")] }

        it "provides access to the work-package attributes" do
          expect(subject.subject).to eq "The current work package 1"
        end
      end

      describe "when the work package did not exist at the only requested date" do
        let(:timestamps) { [Timestamp.parse("2021-01-01T00:00:00Z")] }

        it "has no attributes" do
          expect(subject.attributes).to be_empty
        end
      end
    end

    context "with an array of work packages" do
      let(:work_packages) { [work_package1, work_package2] }

      it "provides access to the work-package attributes" do
        expect(subject.map(&:subject)).to eq ["The current work package 1", "The current work package 2"]
      end
    end

    context "with active record relation of work packages" do
      let(:work_packages) { WorkPackage.order(subject: :asc).all }

      it "provides access to the work-package attributes" do
        expect(subject.map(&:subject)).to eq ["The current work package 1", "The current work package 2"]
      end

      describe "when requesting only historic data" do
        let(:timestamps) { [Timestamp.parse("2022-01-01T00:00:00Z")] }

        it "provides access to the historic work-package attributes" do
          expect(subject.map(&:subject)).to eq ["The original work package 1", "The original work package 2"]
        end
      end
    end
  end

  describe "#attributes_by_timestamp" do
    let(:work_packages) { work_package1 }

    context "with a single work package" do
      it "provides access to the work-package attributes at timestamps" do
        expect(subject.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 1"
        expect(subject.attributes_by_timestamp["PT0S"].subject).to eq "The current work package 1"
      end

      describe "with include_only_changed_attributes: true" do
        let(:include_only_changed_attributes) { true }

        it "provides access to the work-package attributes at timestamps " \
           "where the attribute is different from the work package's attribute" do
          expect(subject.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 1"
        end

        specify "the attributes at timestamps do not include attributes that are the same as the work package's attribute" do
          expect(subject.attributes_by_timestamp["PT0S"].subject).to be_nil
        end
      end

      describe "when requesting only historic data" do
        let(:timestamps) { [Timestamp.parse("2022-01-01T00:00:00Z")] }

        it "provides access to the historic work-package attributes at timestamps" do
          expect(subject.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 1"
        end
      end

      describe "when the work package did not exist yet at the baseline date" do
        let(:timestamps) { [Timestamp.parse("2021-01-01T00:00:00Z"), Timestamp.parse("PT0S")] }

        it "has no attributes at the baseline date" do
          expect(subject.attributes_by_timestamp["2021-01-01T00:00:00Z"]).to be_nil
        end
      end

      describe "when the work package did not exist at the only requested date" do
        let(:timestamps) { [Timestamp.parse("2021-01-01T00:00:00Z")] }

        it "has no attributes at the baseline date, which is the only given date" do
          expect(subject.attributes_by_timestamp["2021-01-01T00:00:00Z"]).to be_nil
        end
      end
    end

    context "with an array of work packages" do
      let(:work_packages) { [work_package1, work_package2] }

      it "provides access to the work-package attributes at timestamps" do
        expect(subject.first.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 1"
        expect(subject.first.attributes_by_timestamp["PT0S"].subject).to eq "The current work package 1"
        expect(subject.last.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 2"
        expect(subject.last.attributes_by_timestamp["PT0S"].subject).to eq "The current work package 2"
      end

      describe "with include_only_changed_attributes: true" do
        let(:include_only_changed_attributes) { true }

        it "provides access to the work-package attributes at timestamps " \
           "where the attribute is different from the work package's attribute" do
          expect(subject.first.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 1"
        end

        specify "the attributes at timestamps do not include attributes that are the same as the work package's attribute" do
          expect(subject.first.attributes_by_timestamp["PT0S"].subject).to be_nil
        end
      end

      describe "when requesting only historic data" do
        let(:timestamps) { [Timestamp.parse("2022-01-01T00:00:00Z")] }

        it "provides access to the historic work-package attributes at timestamps" do
          expect(subject.first.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 1"
          expect(subject.last.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 2"
        end
      end
    end

    context "with active record relation of work packages" do
      let(:work_packages) { WorkPackage.order(subject: :asc).all }

      it "provides access to the work-package attributes at timestamps" do
        expect(subject.first.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 1"
        expect(subject.first.attributes_by_timestamp["PT0S"].subject).to eq "The current work package 1"
        expect(subject.last.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 2"
        expect(subject.last.attributes_by_timestamp["PT0S"].subject).to eq "The current work package 2"
      end

      describe "with include_only_changed_attributes: true" do
        let(:include_only_changed_attributes) { true }

        it "provides access to the work-package attributes at timestamps " \
           "where the attribute is different from the work package's attribute" do
          expect(subject.first.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 1"
        end

        specify "the attributes at timestamps do not include attributes that are the same as the work package's attribute" do
          expect(subject.first.attributes_by_timestamp["PT0S"].subject).to be_nil
        end
      end

      describe "when requesting only historic data" do
        let(:timestamps) { [Timestamp.parse("2022-01-01T00:00:00Z")] }

        it "provides access to the historic work-package attributes at timestamps" do
          expect(subject.first.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 1"
          expect(subject.last.attributes_by_timestamp["2022-01-01T00:00:00Z"].subject).to eq "The original work package 2"
        end
      end
    end
  end

  describe "#exists_at_timestamps" do
    context "with a single work package" do
      let(:work_packages) { work_package1 }

      it "determines for each timestamp whether the journable exists at that timestamp" do
        expect(subject.exists_at_timestamps).to include Timestamp.parse("2022-01-01T00:00:00Z")
        expect(subject.exists_at_timestamps).to include Timestamp.parse("PT0S")
      end

      context "with the work package not being visible currently" do
        let(:other_project) { create(:project) }

        before do
          current_journal_wp1.data.update_column(:project_id, other_project.id)
          work_package1.update_column(:project_id, other_project.id)
        end

        it "reports the work package to only exist in former times" do
          expect(subject.exists_at_timestamps).to include Timestamp.parse("2022-01-01T00:00:00Z")
          expect(subject.exists_at_timestamps).not_to include Timestamp.parse("PT0S")
        end
      end

      context "with the work package not having been visible before but being visible now" do
        let(:other_project) { create(:project) }

        before do
          original_journal_wp1.data.update_column(:project_id, other_project.id)
        end

        it "reports the work package to not exist at that point in time" do
          expect(subject.exists_at_timestamps).to include Timestamp.parse("2022-01-01T00:00:00Z")
          expect(subject.exists_at_timestamps).to include Timestamp.parse("PT0S")
        end
      end

      describe "when providing a query" do
        let(:query) { build_query }
        let(:search_term) { "original" }

        describe "when the work package did not exist yet at the baseline date" do
          let(:timestamps) { [Timestamp.parse("2021-01-01T00:00:00Z"), Timestamp.parse("PT0S")] }
          let(:search_term) { "current" }

          it "does not include the timestamp in the exists_at_timestamps array" do
            expect(subject.exists_at_timestamps).not_to include Timestamp.parse("2021-01-01T00:00:00Z")
            expect(subject.exists_at_timestamps).to include Timestamp.parse("PT0S")
          end
        end
      end

      describe "with include_only_changed_attributes: true" do
        let(:include_only_changed_attributes) { true }

        it "includes the timestamps in the exists_at_timestamps array" do
          expect(subject.exists_at_timestamps).to include Timestamp.parse("2022-01-01T00:00:00Z")
          expect(subject.exists_at_timestamps).to include Timestamp.parse("PT0S")
        end
      end

      describe "when requesting only historic data" do
        let(:timestamps) { [Timestamp.parse("2022-01-01T00:00:00Z")] }

        it "includes the timestamp in the exists_at_timestamps array" do
          expect(subject.exists_at_timestamps).to include Timestamp.parse("2022-01-01T00:00:00Z")
        end
      end

      describe "when the work package did not exist yet at the baseline date" do
        let(:timestamps) { [Timestamp.parse("2021-01-01T00:00:00Z"), Timestamp.parse("PT0S")] }

        it "does not include the timestamp in the exists_at_timestamps array" do
          expect(subject.exists_at_timestamps).not_to include Timestamp.parse("2021-01-01T00:00:00Z")
          expect(subject.exists_at_timestamps).to include Timestamp.parse("PT0S")
        end
      end

      describe "when the work package did not exist at the only requested date" do
        let(:timestamps) { [Timestamp.parse("2021-01-01T00:00:00Z")] }

        it "does not include the timestamp in the exists_at_timestamps array" do
          expect(subject.exists_at_timestamps).not_to include Timestamp.parse("2021-01-01T00:00:00Z")
        end
      end
    end
  end

  describe "#at_timestamp" do
    context "with a single work package" do
      let(:work_packages) { work_package1 }

      it "returns the journable at a former time it existed with the attributes set to the former values" do
        expect(subject.at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")).attributes.slice("subject", "id"))
                      .to eq("subject" => "The original work package 1",
                             "id" => work_package1.id)
      end

      it "returns the journable at the current time" do
        expect(subject.at_timestamp(Timestamp.parse("PT0S")).attributes.slice("subject", "id"))
          .to eq("subject" => "The current work package 1",
                 "id" => work_package1.id)
      end

      it "returns nil for a time it did not exist yet" do
        expect(subject.at_timestamp(Timestamp.parse("2021-01-01T00:00:00Z")))
          .to be_nil
      end

      context "with the work package not being visible currently" do
        let(:other_project) { create(:project) }

        before do
          current_journal_wp1.data.update_column(:project_id, other_project.id)
          work_package1.update_column(:project_id, other_project.id)
        end

        it "returns the journable at a former time it existed with the attributes set to the former values" do
          expect(subject.at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")).attributes.slice("subject", "id"))
            .to eq("subject" => "The original work package 1",
                   "id" => work_package1.id)
        end

        it "returns nil at the current time" do
          expect(subject.at_timestamp(Timestamp.parse("PT0S")))
            .to be_nil
        end
      end

      context "with the work package not having been visible before but being visible now" do
        let(:other_project) { create(:project) }

        before do
          original_journal_wp1.data.update_column(:project_id, other_project.id)
        end

        it "returns the journable at a former time it existed (and was invisible) with the attributes set to the former values" do
          expect(subject.at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")).attributes.slice("subject", "id"))
            .to eq("subject" => "The original work package 1",
                   "id" => work_package1.id)
        end

        it "returns the journable at the current time" do
          expect(subject.at_timestamp(Timestamp.parse("PT0S")).attributes.slice("subject", "id"))
            .to eq("subject" => "The current work package 1",
                   "id" => work_package1.id)
        end
      end
    end
  end

  describe "#historic?" do
    context "with a single work package" do
      let(:work_packages) { work_package1 }

      it "determines whether the journable attributes are historic" do
        expect(subject.historic?).to be false
      end

      describe "when requesting only historic data" do
        let(:timestamps) { [Timestamp.parse("2022-01-01T00:00:00Z")] }

        it "determines whether the journable attributes are historic" do
          expect(subject.historic?).to be true
        end
      end
    end

    context "with an array of work packages" do
      let(:work_packages) { [work_package1, work_package2] }

      describe "when requesting only historic data" do
        let(:timestamps) { [Timestamp.parse("2022-01-01T00:00:00Z")] }

        it "determines whether the journable attributes are historic" do
          expect(subject).to all be_historic
        end
      end
    end

    context "with active record relation of work packages" do
      let(:work_packages) { WorkPackage.all }

      describe "when requesting only historic data" do
        let(:timestamps) { [Timestamp.parse("2022-01-01T00:00:00Z")] }

        it "determines whether the journable attributes are historic" do
          expect(subject).to all be_historic
        end
      end
    end
  end

  describe "#matches_query_filters_at_timestamps" do
    let(:query) { build_query }
    let(:search_term) { "original" }

    context "with a single work package" do
      let(:work_packages) { work_package1 }

      describe "when providing a query" do
        it "determines for each timestamp whether the journable matches the query at that timestamp" do
          expect(subject.matches_query_filters_at_timestamps).to include Timestamp.parse("2022-01-01T00:00:00Z")
          expect(subject.matches_query_filters_at_timestamps).not_to include Timestamp.parse("PT0S")
        end

        describe "when the work package did not exist yet at the baseline date" do
          let(:timestamps) { [Timestamp.parse("2021-01-01T00:00:00Z"), Timestamp.parse("PT0S")] }
          let(:search_term) { "current" }

          it "does not include the timestamp in the matches_query_filters_at_timestamps array" do
            expect(subject.matches_query_filters_at_timestamps).not_to include Timestamp.parse("2021-01-01T00:00:00Z")
            expect(subject.matches_query_filters_at_timestamps).to include Timestamp.parse("PT0S")
          end
        end
      end
    end

    context "with an array of work packages" do
      let(:work_packages) { [work_package1, work_package2] }

      describe "when providing a query" do
        it "determines for each timestamp whether the journables matches the query at that timestamp" do
          expect(subject.first.matches_query_filters_at_timestamps).to include Timestamp.parse("2022-01-01T00:00:00Z")
          expect(subject.first.matches_query_filters_at_timestamps).not_to include Timestamp.parse("PT0S")
          expect(subject.last.matches_query_filters_at_timestamps).to include Timestamp.parse("2022-01-01T00:00:00Z")
          expect(subject.last.matches_query_filters_at_timestamps).not_to include Timestamp.parse("PT0S")
        end
      end
    end

    context "with active record relation of work packages" do
      let(:work_packages) { WorkPackage.all }

      describe "when providing a query" do
        it "determines for each timestamp whether the journables matches the query at that timestamp" do
          expect(subject.first.matches_query_filters_at_timestamps).to include Timestamp.parse("2022-01-01T00:00:00Z")
          expect(subject.first.matches_query_filters_at_timestamps).not_to include Timestamp.parse("PT0S")
          expect(subject.last.matches_query_filters_at_timestamps).to include Timestamp.parse("2022-01-01T00:00:00Z")
          expect(subject.last.matches_query_filters_at_timestamps).not_to include Timestamp.parse("PT0S")
        end
      end
    end
  end

  describe "#baseline_timestamp" do
    let(:journable) { described_class.wrap(work_package1, timestamps:) }

    subject { journable.baseline_timestamp }

    it "provides simplified access to the baseline timestamp, which is the first given timestamp" do
      expect(subject).to eq Timestamp.parse("2022-01-01T00:00:00Z")
    end
  end

  describe "#baseline_attributes" do
    let(:journable) { described_class.wrap(work_package1, timestamps:) }

    subject { journable.baseline_attributes }

    it "provides access to the work-package attributes at the baseline timestamp" do
      expect(subject.subject).to eq "The original work package 1"
    end

    describe "when the work package did not exist yet at the baseline date" do
      let(:timestamps) { [Timestamp.parse("2021-01-01T00:00:00Z"), Timestamp.parse("PT0S")] }

      it "has no baseline attributes" do
        expect(subject).to be_nil
      end
    end

    describe "when the work package did not exist at the only requested date" do
      let(:timestamps) { [Timestamp.parse("2021-01-01T00:00:00Z")] }

      it "has no baseline attributes" do
        expect(subject).to be_nil
      end
    end
  end

  describe "#matches_query_filters_at_baseline_timestamp?" do
    let(:journable) { described_class.wrap(work_package1, timestamps:, query:) }
    let(:query) { build_query }

    subject { journable.matches_query_filters_at_baseline_timestamp? }

    describe "providing a filter that matches at the baseline timestamp" do
      let(:search_term) { "original" }

      it "determines whether the journable matches the query at the baseline timestamp" do
        expect(subject).to be true
      end
    end

    describe "providing a filter that matches at the current timestamp" do
      let(:search_term) { "current" }

      it "determines whether the journable matches the query at the baseline timestamp" do
        expect(subject).to be false
      end
    end
  end

  describe "#current_timestamp" do
    let(:journable) { described_class.wrap(work_package1, timestamps:) }

    subject { journable.current_timestamp }

    it "provides simplified access to the current timestamp, which is the last given timestamp" do
      expect(subject).to eq Timestamp.parse("PT0S")
    end
  end

  describe "#changed_at_timestamp" do
    subject { described_class.wrap(work_package1, timestamps:) }

    context "for a timestamp where the work package did exist" do
      it "returns the changed attributes at the timestamp compared to the current attribute values" do
        expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
          .to contain_exactly("subject")
      end

      context "when the work package includes custom field changes" do
        let!(:custom_field) do
          create(:string_wp_custom_field,
                 name: "String CF",
                 types: project.enabled_types)
        end

        let!(:custom_value) do
          create(:custom_value,
                 custom_field:,
                 customized: work_package1,
                 value: "This is a string value")
        end

        it "returns the changed attributes including custom fields at the timestamp compared to the current attribute values" do
          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly "subject", "custom_field_#{custom_field.id}"
        end
      end
    end

    context "for a timestamp where the work package did not exist" do
      it "returns no changes" do
        expect(subject.changed_at_timestamp(Timestamp.parse("2021-01-01T00:00:00Z")))
          .to be_empty
      end
    end
  end

  describe "target versions" do
    shared_let(:version_a) { create(:version, project:, name: "Version A") }
    shared_let(:version_b) { create(:version, project:, name: "Version B") }

    let(:work_package) do
      create(:work_package,
             subject: "The versioned work package",
             project:,
             version: version_a,
             journals: {
               created_at => {},
               1.day.ago => {}
             })
    end

    subject { described_class.wrap(work_package, timestamps:) }

    def update_target_versions(*versions)
      work_package.target_version_ids_replacements = versions.map(&:id)
      work_package.save!
    end

    describe "#at_timestamp" do
      it "returns the target versions from the journal snapshot, not the current ones" do
        update_target_versions(version_a, version_b)

        expect(subject.at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")).target_versions)
          .to contain_exactly(version_a)
        expect(work_package.reload.target_versions)
          .to contain_exactly(version_a, version_b)
      end

      it "omits snapshotted target versions that were deleted since" do
        update_target_versions(version_a, version_b)
        version_b.destroy!

        # 1 hour in the future so the journal written by the update above is
        # unambiguously in the past, regardless of sub-second timing.
        expect(subject.at_timestamp(Timestamp.parse(1.hour.from_now.iso8601)).target_versions)
          .to contain_exactly(version_a)
      end
    end

    describe "#changed_at_timestamp" do
      context "when the target version was swapped" do
        it "marks both the version and the target versions as changed" do
          update_target_versions(version_b)

          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly("target_versions", "version_id")
        end
      end

      context "when a target version was added alongside the existing one" do
        it "marks only the target versions as changed" do
          update_target_versions(version_a, version_b)

          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly("target_versions")
        end
      end

      context "when one of several target versions was removed" do
        it "marks only the target versions as changed" do
          # Journal rows are stamped by the database clock, so a past removal
          # can't be journalled directly; seed the baseline snapshot instead.
          create(:journal_work_package_version_journal,
                 journal: work_package.journals.first,
                 version: version_b,
                 kind: "target")

          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly("target_versions")
        end
      end

      context "when all target versions were removed" do
        it "marks both the version and the target versions as changed" do
          update_target_versions

          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly("target_versions", "version_id")
        end
      end

      context "when the target versions are unchanged" do
        it "reports no version change" do
          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to be_empty
        end
      end
    end
  end

  describe "observed in versions" do
    shared_let(:version_a) { create(:version, project:, name: "Version A") }
    shared_let(:version_b) { create(:version, project:, name: "Version B") }

    let(:work_package) do
      create(:work_package,
             subject: "The versioned work package",
             project:,
             journals: {
               created_at => {},
               1.day.ago => {}
             })
    end

    subject { described_class.wrap(work_package, timestamps:) }

    def update_observed_in_versions(*versions)
      work_package.observed_in_version_ids_replacements = versions.map(&:id)
      work_package.save!
    end

    describe "#at_timestamp" do
      it "returns the observed in versions from the journal snapshot, not the current ones" do
        # Journal rows are stamped by the database clock, so the baseline snapshot
        # is seeded directly rather than journalled at a past date.
        create(:journal_work_package_version_journal,
               journal: work_package.journals.first,
               version: version_a,
               kind: "observed_in")
        update_observed_in_versions(version_a, version_b)

        expect(subject.at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")).observed_in_versions)
          .to contain_exactly(version_a)
        expect(work_package.reload.observed_in_versions)
          .to contain_exactly(version_a, version_b)
      end

      it "omits snapshotted observed in versions that were deleted since" do
        update_observed_in_versions(version_a, version_b)
        version_b.destroy!

        # 1 hour in the future so the journal written by the update above is
        # unambiguously in the past, regardless of sub-second timing.
        expect(subject.at_timestamp(Timestamp.parse(1.hour.from_now.iso8601)).observed_in_versions)
          .to contain_exactly(version_a)
      end
    end

    describe "#changed_at_timestamp" do
      context "when an observed in version was added" do
        it "marks the observed in versions as changed" do
          update_observed_in_versions(version_a, version_b)

          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly("observed_in_versions")
        end
      end

      context "when one of several observed in versions was removed" do
        it "marks only the observed in versions as changed" do
          # Journal rows are stamped by the database clock, so a past removal
          # can't be journalled directly; seed the baseline snapshot instead.
          create(:journal_work_package_version_journal,
                 journal: work_package.journals.first,
                 version: version_b,
                 kind: "observed_in")

          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly("observed_in_versions")
        end
      end

      context "when all observed in versions were removed" do
        it "marks the observed in versions as changed" do
          create(:journal_work_package_version_journal,
                 journal: work_package.journals.first,
                 version: version_a,
                 kind: "observed_in")

          update_observed_in_versions

          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly("observed_in_versions")
        end
      end

      context "when the observed in versions are unchanged" do
        it "reports no version change" do
          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to be_empty
        end
      end
    end
  end

  describe "labels" do
    shared_let(:label_a) { create(:label) }
    shared_let(:label_b) { create(:label) }

    let(:work_package) do
      create(:work_package,
             subject: "The labeled work package",
             project:,
             journals: {
               created_at => {},
               1.day.ago => {}
             })
    end

    subject { described_class.wrap(work_package, timestamps:) }

    def update_labels(*labels)
      work_package.labels = labels
      work_package.save!
    end

    def seed_baseline_label_journal(label)
      create(:journal_label_journal, journal: work_package.journals.first, label:)
    end

    describe "#at_timestamp" do
      it "returns the labels from the journal snapshot, not the current ones" do
        seed_baseline_label_journal(label_a)
        update_labels(label_a, label_b)

        expect(subject.at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")).labels)
          .to contain_exactly(label_a)
        expect(work_package.reload.labels)
          .to contain_exactly(label_a, label_b)
      end

      it "omits snapshotted labels that were deleted since" do
        update_labels(label_a, label_b)
        label_b.destroy!

        # 1 hour in the future so the journal written by the update above is
        # unambiguously in the past, regardless of sub-second timing.
        expect(subject.at_timestamp(Timestamp.parse(1.hour.from_now.iso8601)).labels)
          .to contain_exactly(label_a)
      end
    end

    describe "#changed_at_timestamp" do
      context "when a label was added" do
        it "marks the labels as changed" do
          update_labels(label_a, label_b)

          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly("labels")
        end
      end

      context "when one of several labels was removed" do
        it "marks only the labels as changed" do
          # Journal rows are stamped by the database clock, so a past removal
          # can't be journalled directly; seed the baseline snapshot instead.
          seed_baseline_label_journal(label_a)
          seed_baseline_label_journal(label_b)
          update_labels(label_a)

          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly("labels")
          expect(subject.send(:changes_at_timestamp, Timestamp.parse("2022-01-01T00:00:00Z"))["labels"])
            .to eq([[label_a.id, label_b.id].sort.join(","), label_a.id.to_s])
        end
      end

      context "when all labels were removed" do
        it "marks the labels as changed" do
          seed_baseline_label_journal(label_a)
          update_labels

          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to contain_exactly("labels")
          expect(subject.send(:changes_at_timestamp, Timestamp.parse("2022-01-01T00:00:00Z"))["labels"])
            .to eq([label_a.id.to_s, nil])
        end
      end

      context "when the label set is unchanged" do
        it "reports no label change" do
          expect(subject.changed_at_timestamp(Timestamp.parse("2022-01-01T00:00:00Z")))
            .to be_empty
        end
      end
    end

    describe "#changes_at_timestamp" do
      it "reports the joined old and new label ids" do
        seed_baseline_label_journal(label_a)
        update_labels(label_a, label_b)

        expect(subject.send(:changes_at_timestamp, Timestamp.parse("2022-01-01T00:00:00Z"))["labels"])
          .to eq([label_a.id.to_s, [label_a.id, label_b.id].sort.join(",")])
      end
    end
  end

  describe "categories" do
    shared_let(:category_a) { create(:category, project:, name: "Alpha") }
    shared_let(:category_b) { create(:category, project:, name: "Bravo") }

    let(:work_package) do
      create(:work_package,
             subject: "The categorized work package",
             project:,
             category: category_a,
             journals: {
               created_at => {},
               1.day.ago => {}
             })
    end
    let(:baseline) { Timestamp.parse("2022-01-01T00:00:00Z") }
    let(:after_update) { Timestamp.parse(1.hour.from_now.iso8601) }

    subject { described_class.wrap(work_package, timestamps:) }

    def update_categories(*categories)
      work_package.category_ids_replacements = categories.map(&:id)
      work_package.save!
    end

    describe "#at_timestamp" do
      context "when the multiple categories gate is active",
              with_flag: { work_package_multiple_categories: true },
              with_settings: { work_package_multiple_categories: true } do
        it "returns the categories from the journal snapshot, not the current ones" do
          update_categories(category_a, category_b)

          expect(subject.at_timestamp(baseline).categories).to contain_exactly(category_a)
          expect(work_package.reload.categories).to contain_exactly(category_a, category_b)
        end

        it "omits snapshotted categories that were deleted since" do
          update_categories(category_a, category_b)
          category_b.destroy!

          expect(subject.at_timestamp(after_update).categories).to contain_exactly(category_a)
        end
      end

      it "returns the single category from the journal snapshot when the gate is inactive" do
        work_package.update!(category: category_b)

        historic = subject.at_timestamp(baseline)

        expect(historic.effective_category).to eq(category_a)
        expect(work_package.reload.effective_category).to eq(category_b)
      end
    end

    describe "#changed_at_timestamp" do
      context "when the stored category_id column of the historic data row differs from its snapshot" do
        it "reads the category from the snapshot and reports no change" do
          work_package.journals.each { it.data.update_column(:category_id, category_b.id) }

          historic = subject.at_timestamp(baseline)

          expect(historic.category_id).to eq(category_a.id)
          expect(historic.effective_category).to eq(category_a)
          expect(subject.changed_at_timestamp(baseline)).to be_empty
        end
      end

      context "when the stored category_id column of the historic data row is NULL" do
        it "derives the category from the snapshot" do
          work_package.journals.each { it.data.update_column(:category_id, nil) }

          expect(subject.at_timestamp(baseline).category_id).to eq(category_a.id)
          expect(subject.changed_at_timestamp(baseline)).to be_empty
        end
      end

      context "when the history holds several categories" do
        let(:work_package) do
          create(:work_package,
                 project:,
                 category: category_b,
                 journals: { created_at => { category_ids: [category_b.id, category_a.id] }, 1.day.ago => {} })
        end

        it "derives the category_id from the alphabetically first one with the gate inactive" do
          historic = subject.at_timestamp(baseline)

          expect(historic.categories).to contain_exactly(category_a, category_b)
          expect(historic.category_id).to eq(category_a.id)
        end

        context "with the gate active",
                with_flag: { work_package_multiple_categories: true },
                with_settings: { work_package_multiple_categories: true } do
          it "pairs the current first category with the historic first category" do
            expect(subject.send(:changes_at_timestamp, baseline))
              .to include("category_id" => [category_b.id, category_a.id],
                          "categories" => [[category_a.id, category_b.id].join(","), category_b.id.to_s])
          end
        end
      end

      context "when the single category was swapped" do
        it "marks both the category and the categories as changed" do
          work_package.update!(category: category_b)

          expect(subject.changed_at_timestamp(baseline))
            .to contain_exactly("category_id", "categories")
          expect(subject.send(:changes_at_timestamp, baseline))
            .to include("category_id" => [category_b.id, category_a.id],
                        "categories" => [category_a.id.to_s, category_b.id.to_s])
        end
      end

      context "when the single category was swapped and only changed attributes are wrapped" do
        subject { described_class.wrap(work_package, timestamps:, include_only_changed_attributes: true) }

        it "exposes the baseline category_id as the attribute at that timestamp" do
          work_package.update!(category: category_b)

          expect(subject.attributes_by_timestamp[baseline.to_s].category_id).to eq(category_a.id)
        end
      end

      context "when a category was added alongside the existing one",
              with_flag: { work_package_multiple_categories: true },
              with_settings: { work_package_multiple_categories: true } do
        it "marks only the categories as changed" do
          update_categories(category_a, category_b)

          expect(subject.changed_at_timestamp(baseline)).to contain_exactly("categories")
          expect(subject.send(:changes_at_timestamp, baseline)["categories"])
            .to eq([category_a.id.to_s, [category_a.id, category_b.id].sort.join(",")])
        end
      end

      context "when the single category was removed" do
        it "marks both the category and the categories as changed" do
          work_package.update!(category: nil)

          expect(subject.at_timestamp(baseline).categories).to contain_exactly(category_a)
          expect(work_package.reload.categories).to be_empty
          expect(subject.send(:changes_at_timestamp, baseline))
            .to include("category_id" => [nil, category_a.id],
                        "categories" => [category_a.id.to_s, nil])
        end
      end

      context "when the categories are unchanged" do
        it "reports no category change" do
          expect(subject.changed_at_timestamp(baseline)).to be_empty
        end
      end
    end
  end
end

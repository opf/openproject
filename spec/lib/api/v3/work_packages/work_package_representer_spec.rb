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

RSpec.describe API::V3::WorkPackages::WorkPackageRepresenter do
  include WorkPackageTypes::VariantRoutes

  include API::V3::Utilities::PathHelper

  let(:member) { build_stubbed(:user) }
  let(:current_user) { member }
  let(:embed_links) { true }
  let(:timestamps) { nil }
  let(:query) { nil }
  let(:excludes) { nil }
  let(:representer) do
    described_class.create(work_package, current_user:, embed_links:, timestamps:, query:, excludes:)
  end
  let(:parent) { nil }
  let(:priority) { build_stubbed(:priority, updated_at: Time.zone.now) }
  let(:assignee) { nil }
  let(:reporter) { nil }
  let(:responsible) { nil }
  let(:schedule_manually) { nil }
  let(:start_date) { Time.zone.today.to_datetime }
  let(:due_date) { Time.zone.today.to_datetime }
  let(:type_milestone) { false }
  let(:estimated_hours) { nil }
  let(:derived_estimated_hours) { nil }
  let(:spent_hours) { 0 }
  let(:derived_start_date) { Time.zone.today - 4.days }
  let(:derived_due_date) { Time.zone.today - 5.days }
  let(:duration) { nil }
  let(:ignore_non_working_days) { true }
  let(:work_package) do
    build_stubbed(:work_package,
                  schedule_manually:,
                  start_date:,
                  due_date:,
                  duration:,
                  done_ratio: 50,
                  parent:,
                  type:,
                  project: workspace,
                  project_phase_definition:,
                  priority:,
                  assigned_to: assignee,
                  reporter:,
                  responsible:,
                  estimated_hours:,
                  derived_estimated_hours:,
                  ignore_non_working_days:,
                  status:) do |wp|
      allow(wp).to receive_messages(available_custom_fields:,
                                    custom_field_values:,
                                    spent_hours:,
                                    derived_start_date:,
                                    derived_due_date:)
    end
  end
  let(:all_permissions) do
    %i[
      view_work_packages
      view_work_package_watchers
      edit_work_packages
      add_work_package_watchers
      delete_work_package_watchers
      manage_work_package_relations
      add_work_package_comments
      add_work_packages
      view_time_entries
      view_changesets
      view_file_links
      manage_file_links
      delete_work_packages
      view_project_phases
    ]
  end
  let(:permissions) { all_permissions }
  let(:workspace) { build_stubbed(:project_with_types, phases: project_phases) }
  let(:project_phase) { build_stubbed(:project_phase, definition: project_phase_definition) }
  let(:other_project_phase) { build_stubbed(:project_phase) }
  let(:project_phases) { [project_phase, other_project_phase].compact }
  let(:project_phase_definition) { build_stubbed(:project_phase_definition) }
  let(:type) do
    type = (workspace && workspace.project_types.first&.type) || build_stubbed(:type)

    type.is_milestone = type_milestone

    type
  end
  let(:status) { build_stubbed(:status, updated_at: Time.zone.now) }
  let(:available_custom_fields) { [] }
  let(:custom_field_values) { [] }

  subject(:generated) { representer.to_json }

  before do
    login_as current_user

    mock_permissions_for(current_user) do |mock|
      permissions.each do |permission|
        perm = OpenProject::AccessControl.permission(permission)
        mock.allow_globally perm.name if perm.global?
        mock.allow_in_project perm.name, project: workspace if perm.project? && workspace
      end
    end

    allow(workspace)
      .to receive(:visible?)
            .and_return(true)
  end

  describe ".new" do
    it "is prevented as .create is to be used" do
      expect { described_class.new(work_package, current_user:, embed_links:) }
        .to raise_error NoMethodError
    end
  end

  include_context "eager loaded work package representer"

  it "fulfills the documented schema" do
    expect(generated).to match_json_schema.from_docs("work_package_model")
  end

  describe "properties" do
    it { is_expected.to include_json("WorkPackage".to_json).at_path("_type") }

    it_behaves_like "property", :_type do
      let(:value) { "WorkPackage" }
    end

    it_behaves_like "property", :id do
      let(:value) { work_package.id }
    end

    describe "displayId" do
      context "when semantic work package ids are active",
              with_settings: { work_packages_identifier: "semantic" } do
        let(:work_package) { build_stubbed(:work_package, identifier: "PROJ-123", project: workspace) }

        it { is_expected.to be_json_eql("PROJ-123".to_json).at_path("displayId") }
      end

      context "when semantic work package ids are not active", :classic_identifiers do
        it { is_expected.to be_json_eql(work_package.id.to_s.to_json).at_path("displayId") }
      end
    end

    it_behaves_like "API V3 formattable", "description" do
      let(:format) { "markdown" }
      let(:raw) { work_package.description }
      let(:html) { "<p class=\"op-uc-p\">#{work_package.description}</p>" }
    end

    describe "scheduleManually" do
      context "when no value" do
        it "renders as false (default value)" do
          expect(subject).to be_json_eql(false.to_json).at_path("scheduleManually")
        end
      end

      context "when false" do
        let(:schedule_manually) { false }

        it "renders as false" do
          expect(subject).to be_json_eql(false.to_json).at_path("scheduleManually")
        end
      end

      context "when true" do
        let(:schedule_manually) { true }

        it "renders as true" do
          expect(subject).to be_json_eql(true.to_json).at_path("scheduleManually")
        end
      end
    end

    describe "hasProjectAttributes" do
      let(:type_variant) { build_stubbed(:type_variant, type:) }
      let(:variant_fields_exist) { false }

      before do
        allow(work_package).to receive(:type_variant).and_return(type_variant)
        fields = instance_double(ActiveRecord::Relation, any?: variant_fields_exist)
        allow(workspace).to receive(:available_custom_fields_for_variant)
          .with(type_variant.id)
          .and_return(fields)
      end

      context "when no custom fields are mapped to the variant" do
        it "renders as false" do
          expect(subject).to be_json_eql(false.to_json).at_path("hasProjectAttributes")
        end
      end

      context "when custom fields are mapped to the variant" do
        let(:variant_fields_exist) { true }

        it "renders as true" do
          expect(subject).to be_json_eql(true.to_json).at_path("hasProjectAttributes")
        end
      end
    end

    describe "startDate" do
      it_behaves_like "has ISO 8601 date only" do
        let(:date) { start_date }
        let(:json_path) { "startDate" }
      end

      context "when it's nil" do
        let(:start_date) { nil }

        it "renders as null" do
          expect(subject).to be_json_eql(nil.to_json).at_path("startDate")
        end
      end

      context "when the work package has a milestone type" do
        let(:type_milestone) { true }

        it "has no startDate" do
          expect(subject).not_to have_json_path("startDate")
        end
      end
    end

    describe "dueDate" do
      context "with a non milestone type" do
        it_behaves_like "has ISO 8601 date only" do
          let(:date) { work_package.due_date }
          let(:json_path) { "dueDate" }
        end

        context "with no finish date" do
          let(:due_date) { nil }

          it "renders as null" do
            expect(subject).to be_json_eql(nil.to_json).at_path("dueDate")
          end
        end
      end

      context "with a milestone type" do
        let(:type_milestone) { true }

        it "with no startDate" do
          expect(subject).not_to have_json_path("dueDate")
        end
      end
    end

    describe "date" do
      context "with a milestone type" do
        let(:type_milestone) { true }

        it_behaves_like "has ISO 8601 date only" do
          let(:date) { due_date } # could just as well be start_date
          let(:json_path) { "date" }
        end

        context "with no finish date" do
          let(:due_date) { nil }

          it "renders as null" do
            expect(subject).to be_json_eql(nil.to_json).at_path("date")
          end
        end
      end

      context "with not a milestone type" do
        it "with no date" do
          expect(subject).not_to have_json_path("date")
        end
      end

      describe "derivedStartDate" do
        it_behaves_like "has ISO 8601 date only" do
          let(:date) { derived_start_date }
          let(:json_path) { "derivedStartDate" }
        end

        context "with no derived start date" do
          let(:derived_start_date) { nil }

          it "renders as null" do
            expect(subject)
              .to be_json_eql(nil.to_json)
                    .at_path("derivedStartDate")
          end
        end

        context "when the work package has a milestone type" do
          let(:type_milestone) { true }

          it "with no derivedStartDate" do
            expect(subject)
              .not_to have_json_path("derivedStartDate")
          end
        end
      end

      describe "derivedDueDate" do
        it_behaves_like "has ISO 8601 date only" do
          let(:date) { derived_due_date }
          let(:json_path) { "derivedDueDate" }
        end

        context "with no derived due date" do
          let(:derived_due_date) { nil }

          it "renders as null" do
            expect(subject)
              .to be_json_eql(nil.to_json)
                    .at_path("derivedDueDate")
          end
        end

        context "when the work package has a milestone type" do
          let(:type_milestone) { true }

          it "with no derivedDueDate" do
            expect(subject)
              .not_to have_json_path("derivedDueDate")
          end
        end
      end

      describe "duration" do
        let(:duration) { 6 }

        it { is_expected.to be_json_eql("P6D".to_json).at_path("duration") }

        context "with no duration" do
          let(:duration) { nil }

          it "renders as null" do
            expect(subject).to be_json_eql(nil.to_json).at_path("duration")
          end
        end

        context "when the work_package is a milestone" do
          let(:type_milestone) { true }

          it "with no duration" do
            expect(subject).not_to have_json_path("duration")
          end
        end
      end

      describe "ignoreNonWorkingDays" do
        let(:ignore_non_working_days) { true }

        context "with the value being `true`" do
          it { is_expected.to be_json_eql(true.to_json).at_path("ignoreNonWorkingDays") }
        end

        context "with the value being `false`" do
          let(:ignore_non_working_days) { false }

          it { is_expected.to be_json_eql(false.to_json).at_path("ignoreNonWorkingDays") }
        end
      end

      describe "createdAt" do
        it_behaves_like "has UTC ISO 8601 date and time" do
          let(:date) { work_package.created_at }
          let(:json_path) { "createdAt" }
        end
      end

      describe "updatedAt" do
        it_behaves_like "has UTC ISO 8601 date and time" do
          let(:date) { work_package.updated_at }
          let(:json_path) { "updatedAt" }
        end
      end

      it { is_expected.to have_json_path("subject") }

      describe "lock version" do
        it { is_expected.to have_json_path("lockVersion") }

        it { is_expected.to have_json_type(Integer).at_path("lockVersion") }

        it { is_expected.to be_json_eql(work_package.lock_version.to_json).at_path("lockVersion") }
      end

      describe "readonly" do
        context "with no status" do
          let(:status) { nil }

          it "renders nothing" do
            expect(subject).not_to have_json_path("readonly")
          end
        end

        context "when false", with_ee: %i[readonly_work_packages] do
          let(:status) { build_stubbed(:status, is_readonly: false) }

          it "renders as false" do
            expect(subject).to be_json_eql(false.to_json).at_path("readonly")
          end
        end

        context "when true", with_ee: %i[readonly_work_packages] do
          let(:status) { build_stubbed(:status, is_readonly: true) }

          it "renders as true" do
            expect(subject).to be_json_eql(true.to_json).at_path("readonly")
          end
        end
      end

      describe "estimatedTime" do
        let(:estimated_hours) { 6.5 }

        it { is_expected.to be_json_eql("PT6H30M".to_json).at_path("estimatedTime") }
      end

      describe "derivedEstimatedTime" do
        let(:derived_estimated_hours) { 3.75 }

        it { is_expected.to be_json_eql("PT3H45M".to_json).at_path("derivedEstimatedTime") }
      end

      describe "percentageDone" do
        describe "work package done ratio setting behavior" do
          context "when setting enabled" do
            it { expect(parse_json(subject)["percentageDone"]).to eq(50) }
          end
        end
      end

      describe "custom fields" do
        let(:available_custom_fields) { [build_stubbed(:integer_wp_custom_field)] }

        it "uses a CustomFieldInjector" do
          allow(API::V3::Utilities::CustomFieldInjector).to receive(:create_value_representer).and_call_original
          representer.to_json
          expect(API::V3::Utilities::CustomFieldInjector).to have_received(:create_value_representer)
        end
      end
    end
  end

  describe "_links" do
    let(:project) { workspace }

    it_behaves_like "has a titled link" do
      let(:link) { "self" }
      let(:href) { "/api/v3/work_packages/#{work_package.id}" }
      let(:title) { work_package.subject }
    end

    describe "update links" do
      describe "update by form" do
        it_behaves_like "has an untitled link" do
          let(:link) { "update" }
          let(:href) { api_v3_paths.work_package_form(work_package.id) }
        end

        it "is a post link" do
          expect(subject).to be_json_eql("post".to_json).at_path("_links/update/method")
        end
      end

      describe "immediate update" do
        it_behaves_like "has an untitled link" do
          let(:link) { "updateImmediately" }
          let(:href) { api_v3_paths.work_package(work_package.id) }
        end

        it "is a patch link" do
          expect(subject).to be_json_eql("patch".to_json).at_path("_links/updateImmediately/method")
        end
      end

      context "when user is not allowed to edit work packages" do
        let(:permissions) { all_permissions - [:edit_work_packages] }

        it_behaves_like "has no link" do
          let(:link) { "update" }
        end

        it_behaves_like "has no link" do
          let(:link) { "updateImmediately" }
        end
      end

      context "when user lacks edit permission but has assign_versions" do
        let(:permissions) { all_permissions - [:edit_work_packages] + [:assign_versions] }

        it_behaves_like "has an untitled link" do
          let(:link) { "update" }
          let(:href) { api_v3_paths.work_package_form(work_package.id) }
        end

        it_behaves_like "has an untitled link" do
          let(:link) { "updateImmediately" }
          let(:href) { api_v3_paths.work_package(work_package.id) }
        end
      end

      context "when user lacks edit permission but has change_work_package_status" do
        let(:permissions) { all_permissions - [:edit_work_packages] + [:change_work_package_status] }

        it_behaves_like "has an untitled link" do
          let(:link) { "update" }
          let(:href) { api_v3_paths.work_package_form(work_package.id) }
        end

        it_behaves_like "has an untitled link" do
          let(:link) { "updateImmediately" }
          let(:href) { api_v3_paths.work_package(work_package.id) }
        end
      end
    end

    describe "status" do
      it_behaves_like "has a titled link" do
        let(:link) { "status" }
        let(:href) { "/api/v3/statuses/#{work_package.status_id}" }
        let(:title) { work_package.status.name }
      end
    end

    describe "type" do
      it_behaves_like "has a titled link" do
        let(:link) { "type" }
        let(:href) { "/api/v3/types/#{work_package.type_id}" }
        let(:title) { work_package.type.name }
      end
    end

    describe "author" do
      it_behaves_like "has a titled link" do
        let(:link) { "author" }
        let(:href) { "/api/v3/users/#{work_package.author.id}" }
        let(:title) { work_package.author.name }
      end
    end

    describe "reporter" do
      context "as a user" do
        let(:reporter) { build_stubbed(:user) }

        it_behaves_like "has a titled link" do
          let(:link) { "reporter" }
          let(:href) { "/api/v3/users/#{work_package.reporter.id}" }
          let(:title) { work_package.reporter.name }
        end
      end
    end

    describe "assignee" do
      context "as a user" do
        let(:assignee) { build_stubbed(:user) }

        it_behaves_like "has a titled link" do
          let(:link) { "assignee" }
          let(:href) { "/api/v3/users/#{work_package.assigned_to.id}" }
          let(:title) { work_package.assigned_to.name }
        end
      end

      context "as a group" do
        let(:assignee) { build_stubbed(:group) }

        it_behaves_like "has a titled link" do
          let(:link) { "assignee" }
          let(:href) { "/api/v3/groups/#{work_package.assigned_to.id}" }
          let(:title) { work_package.assigned_to.name }
        end
      end

      context "as a placeholder user" do
        let(:assignee) { build_stubbed(:placeholder_user) }

        it_behaves_like "has a titled link" do
          let(:link) { "assignee" }
          let(:href) { "/api/v3/placeholder_users/#{work_package.assigned_to.id}" }
          let(:title) { work_package.assigned_to.name }
        end
      end

      context "as a deleted user" do
        let(:assignee) { build_stubbed(:deleted_user) }

        it_behaves_like "has a titled link" do
          let(:link) { "assignee" }
          let(:href) { "/api/v3/users/#{work_package.assigned_to.id}" }
          let(:title) { work_package.assigned_to.name }
        end
      end

      context "as not set" do
        it_behaves_like "has an empty link" do
          let(:link) { "assignee" }
        end
      end
    end

    describe "responsible" do
      context "as a user" do
        let(:responsible) { build_stubbed(:user) }

        it_behaves_like "has a titled link" do
          let(:link) { "responsible" }
          let(:href) { "/api/v3/users/#{work_package.responsible.id}" }
          let(:title) { work_package.responsible.name }
        end
      end

      context "as a group" do
        let(:responsible) { build_stubbed(:group) }

        it_behaves_like "has a titled link" do
          let(:link) { "responsible" }
          let(:href) { "/api/v3/groups/#{work_package.responsible.id}" }
          let(:title) { work_package.responsible.name }
        end
      end

      context "as a placeholder user" do
        let(:responsible) { build_stubbed(:placeholder_user) }

        it_behaves_like "has a titled link" do
          let(:link) { "responsible" }
          let(:href) { "/api/v3/placeholder_users/#{work_package.responsible.id}" }
          let(:title) { work_package.responsible.name }
        end
      end

      context "as a deleted user" do
        let(:responsible) { build_stubbed(:deleted_user) }

        it_behaves_like "has a titled link" do
          let(:link) { "responsible" }
          let(:href) { "/api/v3/users/#{work_package.responsible.id}" }
          let(:title) { work_package.responsible.name }
        end
      end

      context "as not set" do
        it_behaves_like "has an empty link" do
          let(:link) { "responsible" }
        end
      end
    end

    describe "revisions" do
      it_behaves_like "has an untitled link" do
        let(:link) { "revisions" }
        let(:href) do
          api_v3_paths.work_package_revisions(work_package.id)
        end
      end

      context "when user lacks the view_changesets permission" do
        let(:permissions) { all_permissions - [:view_changesets] }

        it_behaves_like "has no link" do
          let(:link) { "revisions" }
        end
      end
    end

    describe "version", with_settings: { work_package_multiple_versions: false } do
      let(:embedded_path) { "_embedded/version" }
      let(:href_path) { "_links/version/href" }

      context "when no version set" do
        it_behaves_like "has an empty link" do
          let(:link) { "version" }
        end
      end

      context "when version is set" do
        let(:version) { build_stubbed(:version, project: workspace) }

        before do
          allow(work_package).to receive(:target_versions).and_return([version])
        end

        it_behaves_like "has a titled link" do
          let(:link) { "version" }
          let(:href) { api_v3_paths.version(version.id) }
          let(:title) { version.to_s }
        end

        it "has the version embedded" do
          expect(subject).to be_json_eql("Version".to_json).at_path("#{embedded_path}/_type")
          expect(subject).to be_json_eql(version.name.to_json).at_path("#{embedded_path}/name")
        end
      end

      context "when multiple versions is active", with_settings: { work_package_multiple_versions: true } do
        let(:version) { build_stubbed(:version, project: workspace) }

        before do
          allow(work_package).to receive(:target_versions).and_return([version])
        end

        it "renders neither the deprecated version link nor the embedded resource" do
          expect(subject).not_to have_json_path("_links/version")
          expect(subject).not_to have_json_path("_embedded/version")
        end
      end
    end

    describe "targetVersions" do
      context "when no version is set" do
        it "renders an empty links collection and an empty embedded collection" do
          expect(subject).to have_json_size(0).at_path("_links/targetVersions")
          expect(subject).to have_json_size(0).at_path("_embedded/targetVersions")
        end
      end

      context "when a version is set" do
        let!(:version) { create(:version, project: workspace) }

        before do
          allow(work_package).to receive(:target_versions).and_return([version])
        end

        it "wraps the version in the links collection" do
          expect(subject).to have_json_size(1).at_path("_links/targetVersions")
          expect(subject)
            .to be_json_eql(api_v3_paths.version(version.id).to_json)
            .at_path("_links/targetVersions/0/href")
          expect(subject)
            .to be_json_eql(version.name.to_json)
            .at_path("_links/targetVersions/0/title")
        end

        it "wraps the version in the embedded collection" do
          expect(subject).to have_json_size(1).at_path("_embedded/targetVersions")
          expect(subject)
            .to be_json_eql("Version".to_json)
            .at_path("_embedded/targetVersions/0/_type")
          expect(subject)
            .to be_json_eql(version.name.to_json)
            .at_path("_embedded/targetVersions/0/name")
        end
      end

      context "when versions are assigned but not yet persisted" do
        let!(:version) { create(:version, project: workspace) }
        let!(:other_version) { create(:version, project: workspace) }

        before do
          work_package.target_version_ids_replacements = [other_version.id, version.id]
        end

        it "renders the pending versions in their requested order" do
          expect(subject).to have_json_size(2).at_path("_links/targetVersions")
          expect(subject)
            .to be_json_eql(api_v3_paths.version(other_version.id).to_json)
            .at_path("_links/targetVersions/0/href")
          expect(subject)
            .to be_json_eql(api_v3_paths.version(version.id).to_json)
            .at_path("_links/targetVersions/1/href")
        end

        it "embeds the pending versions" do
          expect(subject).to have_json_size(2).at_path("_embedded/targetVersions")
          expect(subject)
            .to be_json_eql(other_version.name.to_json)
            .at_path("_embedded/targetVersions/0/name")
        end
      end
    end

    describe "observedInVersions" do
      context "when no version is set" do
        it "renders an empty links collection and an empty embedded collection" do
          expect(subject).to have_json_size(0).at_path("_links/observedInVersions")
          expect(subject).to have_json_size(0).at_path("_embedded/observedInVersions")
        end
      end

      context "when a version is set" do
        let!(:version) { create(:version, project: workspace) }

        before do
          allow(work_package).to receive(:observed_in_versions).and_return([version])
        end

        it "wraps the version in the links collection" do
          expect(subject).to have_json_size(1).at_path("_links/observedInVersions")
          expect(subject)
            .to be_json_eql(api_v3_paths.version(version.id).to_json)
            .at_path("_links/observedInVersions/0/href")
          expect(subject)
            .to be_json_eql(version.name.to_json)
            .at_path("_links/observedInVersions/0/title")
        end

        it "wraps the version in the embedded collection" do
          expect(subject).to have_json_size(1).at_path("_embedded/observedInVersions")
          expect(subject)
            .to be_json_eql("Version".to_json)
            .at_path("_embedded/observedInVersions/0/_type")
          expect(subject)
            .to be_json_eql(version.name.to_json)
            .at_path("_embedded/observedInVersions/0/name")
        end
      end

      context "when versions are assigned but not yet persisted" do
        let!(:version) { create(:version, project: workspace) }
        let!(:other_version) { create(:version, project: workspace) }

        before do
          work_package.observed_in_version_ids_replacements = [other_version.id, version.id]
        end

        it "renders the pending versions in their requested order" do
          expect(subject).to have_json_size(2).at_path("_links/observedInVersions")
          expect(subject)
            .to be_json_eql(api_v3_paths.version(other_version.id).to_json)
            .at_path("_links/observedInVersions/0/href")
          expect(subject)
            .to be_json_eql(api_v3_paths.version(version.id).to_json)
            .at_path("_links/observedInVersions/1/href")
        end

        it "embeds the pending versions" do
          expect(subject).to have_json_size(2).at_path("_embedded/observedInVersions")
          expect(subject)
            .to be_json_eql(other_version.name.to_json)
            .at_path("_embedded/observedInVersions/0/name")
        end
      end
    end

    describe "labels" do
      before { work_package.label_name_replacements = ["Needs triage"] }

      it "links the pending label by title without an href and does not embed it" do
        expect(subject).to have_json_size(1).at_path("_links/labels")
        expect(subject).to be_json_eql(nil.to_json).at_path("_links/labels/0/href")
        expect(subject).to be_json_eql("Needs triage".to_json).at_path("_links/labels/0/title")
        expect(subject).to have_json_size(0).at_path("_embedded/labels")
      end
    end

    describe "project" do
      it_behaves_like "has workspace linked"
    end

    describe "projectPhase" do
      context "with a phase being set" do
        it_behaves_like "has a titled link" do
          let(:link) { "projectPhase" }
          let(:href) { api_v3_paths.project_phase(project_phase.id) }
          let(:title) { project_phase.name }
        end
      end

      context "without a phase being set" do
        before do
          work_package.project_phase_definition = nil
        end

        it_behaves_like "has an empty link" do
          let(:link) { "projectPhase" }
        end
      end

      context "with the phase not existing in the project" do
        let(:project_phase) { nil }

        it_behaves_like "has an empty link" do
          let(:link) { "projectPhase" }
        end
      end

      context "with the phase being inactive in the project" do
        let(:project_phase) { build_stubbed(:project_phase, active: false, definition: project_phase_definition) }

        it_behaves_like "has an empty link" do
          let(:link) { "projectPhase" }
        end
      end

      context "without the user being allowed to see the reference" do
        let(:permissions) { all_permissions - [:view_project_phases] }

        it_behaves_like "has no link" do
          let(:link) { "projectPhase" }
        end
      end

      context "without any phase existing in the project" do
        let(:project_phases) { [] }

        it_behaves_like "has no link" do
          let(:link) { "projectPhase" }
        end
      end

      context "without any phase active in the project" do
        before do
          project_phases.each { |phase| phase.active = false }
        end

        it_behaves_like "has no link" do
          let(:link) { "projectPhase" }
        end
      end
    end

    describe "projectPhaseDefinition" do
      let(:link) { "projectPhaseDefinition" }

      context "with a phase being set" do
        it_behaves_like "has a titled link" do
          let(:href) { "/api/v3/project_phase_definitions/#{work_package.project_phase_definition_id}" }
          let(:title) { work_package.project_phase_definition.name }
        end
      end

      context "without a phase being set" do
        before do
          work_package.project_phase_definition = nil
        end

        it_behaves_like "has an untitled link" do
          let(:href) { nil }
        end
      end

      context "with the phase not existing in the project" do
        let(:project_phases) { [other_project_phase] }

        it_behaves_like "has an untitled link" do
          let(:href) { nil }
        end
      end

      context "with the phase being inactive in the project" do
        let(:project_phase) { build_stubbed(:project_phase, active: false, definition: project_phase_definition) }

        it_behaves_like "has an untitled link" do
          let(:href) { nil }
        end
      end

      context "without the user being allowed to see the reference" do
        let(:permissions) { all_permissions - [:view_project_phases] }

        it_behaves_like "has no link"
      end

      context "with caching where the first user is allowed and the second is not allowed to see the reference" do
        let(:permissions) { all_permissions - [:view_project_phases] }
        let(:admin) { build_stubbed(:admin) }

        before do
          described_class
            .create(work_package, current_user: admin, embed_links:, timestamps:, query:)
            .to_json
        end

        it_behaves_like "has no link"
      end
    end

    describe "category",
             with_flag: { work_package_multiple_categories: false },
             with_settings: { work_package_multiple_categories: false } do
      let(:embedded_path) { "_embedded/category" }
      let(:href_path) { "_links/category/href" }

      context "when no category set" do
        it_behaves_like "has an empty link" do
          let(:link) { "category" }
        end
      end

      context "when category is set" do
        let!(:category) { build_stubbed(:category) }

        before do
          allow(work_package).to receive(:categories).and_return([category])
        end

        it_behaves_like "has a titled link" do
          let(:link) { "category" }
          let(:href) { api_v3_paths.category(category.id) }
          let(:title) { category.name }
        end

        it "has the category embedded" do
          expect(subject).to have_json_type(Hash).at_path("_embedded/category")
          expect(subject).to be_json_eql("Category".to_json).at_path("#{embedded_path}/_type")
          expect(subject).to be_json_eql(category.name.to_json).at_path("#{embedded_path}/name")
        end
      end

      context "when more than one category is set" do
        let!(:backend) { create(:category, name: "Backend") }
        let!(:api) { create(:category, name: "api") }

        before do
          allow(work_package).to receive(:categories).and_return([backend, api])
        end

        it_behaves_like "has a titled link" do
          let(:link) { "category" }
          let(:href) { api_v3_paths.category(api.id) }
          let(:title) { api.name }
        end
      end

      context "when multiple categories is active",
              with_flag: { work_package_multiple_categories: true },
              with_settings: { work_package_multiple_categories: true } do
        let(:category) { build_stubbed(:category) }

        before do
          allow(work_package).to receive(:categories).and_return([category])
        end

        it "renders neither the deprecated category link nor the embedded resource" do
          expect(subject).not_to have_json_path("_links/category")
          expect(subject).not_to have_json_path("_embedded/category")
        end
      end
    end

    describe "categories" do
      context "when no category is set" do
        it "renders an empty links collection and an empty embedded collection" do
          expect(subject).to have_json_size(0).at_path("_links/categories")
          expect(subject).to have_json_size(0).at_path("_embedded/categories")
        end
      end

      context "when categories are set" do
        let(:backend) { build_stubbed(:category, name: "Backend") }
        let(:api) { build_stubbed(:category, name: "api") }

        before do
          allow(work_package).to receive(:categories).and_return([api, backend])
        end

        it "lists the categories in the links collection" do
          expect(subject).to have_json_size(2).at_path("_links/categories")
          expect(subject).to be_json_eql(api_v3_paths.category(api.id).to_json).at_path("_links/categories/0/href")
          expect(subject).to be_json_eql(api.name.to_json).at_path("_links/categories/0/title")
          expect(subject).to be_json_eql(api_v3_paths.category(backend.id).to_json).at_path("_links/categories/1/href")
        end

        it "lists the categories in the embedded collection" do
          expect(subject).to have_json_size(2).at_path("_embedded/categories")
          expect(subject).to be_json_eql("Category".to_json).at_path("_embedded/categories/0/_type")
          expect(subject).to be_json_eql(api.name.to_json).at_path("_embedded/categories/0/name")
        end
      end

      context "when categories are assigned but not yet persisted" do
        let(:project) { create(:project) }
        let!(:backend) { create(:category, project:, name: "Backend") }
        let!(:api) { create(:category, project:, name: "api") }

        before do
          work_package.category_ids_replacements = [api.id, backend.id]
        end

        it "renders the pending categories ordered by id" do
          expect(subject).to have_json_size(2).at_path("_links/categories")
          expect(subject).to be_json_eql(api_v3_paths.category(backend.id).to_json).at_path("_links/categories/0/href")
          expect(subject).to be_json_eql(api_v3_paths.category(api.id).to_json).at_path("_links/categories/1/href")
        end
      end
    end

    describe "priority" do
      it_behaves_like "has a titled link" do
        let(:link) { "priority" }
        let(:href) { api_v3_paths.priority(priority.id) }
        let(:title) { priority.name }
      end

      it "has the priority embedded" do
        expect(subject).to be_json_eql("Priority".to_json).at_path("_embedded/priority/_type")
        expect(subject).to be_json_eql(priority.name.to_json).at_path("_embedded/priority/name")
      end
    end

    describe "schema" do
      it_behaves_like "has an untitled link" do
        let(:link) { "schema" }
        let(:href) do
          api_v3_paths.work_package_schema(work_package.project.id, work_package.type.id)
        end
      end
    end

    describe "attachments" do
      it_behaves_like "has an untitled link" do
        let(:link) { "attachments" }
        let(:href) { api_v3_paths.attachments_by_work_package(work_package.id) }
      end

      it "embeds the attachments as collection" do
        expect(subject).to be_json_eql("Collection".to_json).at_path("_embedded/attachments/_type")
      end

      it_behaves_like "has an untitled link" do
        let(:link) { "addAttachment" }
        let(:href) { api_v3_paths.attachments_by_work_package(work_package.id) }
      end

      context "when work package blocked" do
        before do
          allow(work_package).to receive(:readonly_status?).and_return true
        end

        it_behaves_like "has no link" do
          let(:link) { "addAttachment" }
        end
      end

      it "addAttachments is a post link" do
        expect(subject).to be_json_eql("post".to_json).at_path("_links/addAttachment/method")
      end

      context "when user is not allowed to edit work packages" do
        let(:permissions) { all_permissions - %i[edit_work_packages] }

        it_behaves_like "has no link" do
          let(:link) { "addAttachment" }
        end
      end
    end

    describe "fileLinks" do
      it_behaves_like "has an untitled link" do
        let(:link) { "fileLinks" }
        let(:href) { api_v3_paths.file_links(work_package.id) }
      end

      it_behaves_like "has an untitled action link" do
        let(:permission) { :manage_file_links }
        let(:link) { "addFileLink" }
        let(:href) { api_v3_paths.file_links(work_package.id) }
        let(:method) { "post" }
      end

      context "when user has no permission to view file links" do
        let(:permissions) { all_permissions - %i[view_file_links] }

        it_behaves_like "has no link" do
          let(:link) { "fileLinks" }
        end
      end
    end

    context "when the user is not watching the work package" do
      it "has a link to watch" do
        expect(subject)
          .to be_json_eql(api_v3_paths.work_package_watchers(work_package.id).to_json)
                .at_path("_links/watch/href")
      end

      it "does not have a link to unwatch" do
        expect(subject).not_to have_json_path("_links/unwatch/href")
      end
    end

    context "when the user is watching the work package" do
      let(:watchers) { [build_stubbed(:watcher, watchable: work_package, user: current_user)] }

      before do
        allow(work_package)
          .to receive(:watchers)
                .and_return(watchers)
      end

      it "has a link to unwatch" do
        expect(subject)
          .to be_json_eql(api_v3_paths.watcher(current_user.id, work_package.id).to_json)
                .at_path("_links/unwatch/href")
      end

      it "does not have a link to watch" do
        expect(subject).not_to have_json_path("_links/watch/href")
      end
    end

    context "when the user has permission to add comments" do
      it "has a link to add comment" do
        expect(subject).to have_json_path("_links/addComment")
      end
    end

    context "when the user does not have the permission to add comments" do
      let(:permissions) { all_permissions - [:add_work_package_comments] }

      it "does not have a link to add comment" do
        expect(subject).not_to have_json_path("_links/addComment/href")
      end
    end

    context "when the user has the permission to add and remove watchers" do
      it "has a link to add watcher" do
        expect(subject).to be_json_eql(
          api_v3_paths.work_package_watchers(work_package.id).to_json
        )
          .at_path("_links/addWatcher/href")
      end

      it "has a link to remove watcher" do
        expect(subject).to be_json_eql(
          api_v3_paths.watcher("{user_id}", work_package.id).to_json
        )
          .at_path("_links/removeWatcher/href")
      end
    end

    context "when the user does not have the permission to add watchers" do
      let(:permissions) { all_permissions - [:add_work_package_watchers] }

      it "does not have a link to add watcher" do
        expect(subject).not_to have_json_path("_links/addWatcher/href")
      end
    end

    context "when the user does not have the permission to remove watchers" do
      let(:permissions) { all_permissions - [:delete_work_package_watchers] }

      it "does not have a link to remove watcher" do
        expect(subject).not_to have_json_path("_links/removeWatcher/href")
      end
    end

    describe "watchers link" do
      context "when the user is allowed to see watchers" do
        it_behaves_like "has an untitled link" do
          let(:link) { "watchers" }
          let(:href) { api_v3_paths.work_package_watchers work_package.id }
        end
      end

      context "when the user is not allowed to see watchers" do
        let(:permissions) { all_permissions - [:view_work_package_watchers] }

        it_behaves_like "has no link" do
          let(:link) { "watchers" }
        end
      end
    end

    describe "relations" do
      it_behaves_like "has an untitled link" do
        let(:link) { "relations" }
        let(:href) { "/api/v3/work_packages/#{work_package.id}/relations" }
      end

      context "when the user has the permission to manage relations" do
        it "has a link to add relation" do
          expect(subject).to have_json_path("_links/addRelation/href")
        end
      end

      context "when the user does not have the permission to manage relations" do
        let(:permissions) { all_permissions - [:manage_work_package_relations] }

        it "does not have a link to add relation" do
          expect(subject).not_to have_json_path("_links/addRelation/href")
        end
      end
    end

    context "when the user has the permission to add work packages" do
      it "has a link to add child" do
        expect(subject).to be_json_eql(api_v3_paths.work_packages_by_workspace(project.identifier).to_json)
                             .at_path("_links/addChild/href")
      end
    end

    context "when the user does not have the permission to add work packages" do
      let(:permissions) { all_permissions - [:add_work_packages] }

      it "does not have a link to add child" do
        expect(subject).not_to have_json_path("_links/addChild/href")
      end
    end

    describe "linked relations" do
      let(:project) { create(:project, public: false) }
      let(:forbidden_project) { create(:project, public: false) }
      let(:user) { create(:user, member_with_permissions: { project => %i[view_work_packages edit_work_packages] }) }

      before do
        login_as(user)
        allow(Setting).to receive(:cross_project_work_package_relations?).and_return(true)
      end

      describe "parent" do
        let(:visible_parent) do
          build_stubbed(:work_package) do |wp|
            allow(wp)
              .to receive(:visible?)
                    .and_return(true)
          end
        end
        let(:invisible_parent) do
          build_stubbed(:work_package) do |wp|
            allow(wp)
              .to receive(:visible?)
                    .and_return(false)
          end
        end

        context "with no parent" do
          it_behaves_like "has an empty link" do
            let(:link) { "parent" }
          end
        end

        context "when parent is visible" do
          let(:parent) { visible_parent }

          it_behaves_like "has a titled link" do
            let(:link) { "parent" }
            let(:href) { api_v3_paths.work_package(visible_parent.id) }
            let(:title) { visible_parent.subject }
          end

          it "exposes displayId on the parent link" do
            expect(parse_json(subject).dig("_links", "parent", "displayId"))
              .to eq(visible_parent.display_id.to_s)
          end
        end

        context "when parent not visible" do
          let(:parent) { invisible_parent }

          it_behaves_like "has an empty link" do
            let(:link) { "parent" }
          end
        end
      end

      describe "ancestors" do
        let(:root) { build_stubbed(:work_package, project: workspace) }
        let(:intermediate) do
          build_stubbed(:work_package, parent: root, project: workspace)
        end

        context "when ancestors are visible" do
          before do
            allow(work_package).to receive(:visible_ancestors)
                                     .and_return([root, intermediate])
          end

          it "renders two items in ancestors" do
            expect(subject).to have_json_size(2).at_path("_links/ancestors")
            expect(parse_json(subject)["_links"]["ancestors"][0]["title"])
              .to eq(root.subject)
            expect(parse_json(subject)["_links"]["ancestors"][1]["title"])
              .to eq(intermediate.subject)
            expect(work_package).to have_received(:visible_ancestors)
          end

          it "exposes displayId on each ancestor link" do
            links = parse_json(subject)["_links"]["ancestors"]
            expect(links[0]["displayId"]).to eq(root.display_id.to_s)
            expect(links[1]["displayId"]).to eq(intermediate.display_id.to_s)
          end
        end

        context "when ancestors are invisible" do
          before do
            allow(work_package).to receive(:visible_ancestors)
                                     .and_return([])
          end

          it "renders empty ancestors" do
            expect(subject).to have_json_size(0).at_path("_links/ancestors")
            expect(work_package).to have_received(:visible_ancestors)
          end
        end
      end

      describe "children" do
        let(:project) { create(:project) }
        let(:work_package) { create(:work_package, project:) }
        let!(:forbidden_work_package) do
          create(:work_package,
                 project: forbidden_project,
                 parent: work_package)
        end

        it { expect(subject).not_to have_json_path("_links/children") }

        context "with visible and invisible children" do
          let!(:child) do
            create(:work_package,
                   project:,
                   parent: work_package)
          end

          it { expect(subject).to have_json_size(1).at_path("_links/children") }

          it do
            expect(parse_json(subject)["_links"]["children"][0]["title"]).to eq(child.subject)
          end

          it "exposes displayId on each child link" do
            expect(parse_json(subject)["_links"]["children"][0]["displayId"]).to eq(child.display_id.to_s)
          end
        end
      end
    end

    it_behaves_like "has an untitled action link" do
      let(:link) { "delete" }
      let(:href) { api_v3_paths.work_package(work_package.id) }
      let(:method) { :delete }
      let(:permission) { :delete_work_packages }
    end

    describe "move" do
      it_behaves_like "has a titled action link" do
        let(:link) { "move" }
        let(:href) { "/work_packages/#{work_package.id}/move/new" }
        let(:permission) { :move_work_packages }
        let(:title) { "Move work package '#{work_package.subject}'" }
      end

      context "in semantic mode",
              with_settings: { work_packages_identifier: "semantic" } do
        let(:work_package) { build_stubbed(:work_package, identifier: "PROJ-7", project: workspace) }

        it_behaves_like "has a titled action link" do
          let(:link) { "move" }
          let(:href) { "/work_packages/#{work_package.display_id}/move/new" }
          let(:permission) { :move_work_packages }
          let(:title) { "Move work package '#{work_package.subject}'" }
        end
      end
    end

    describe "copy" do
      it_behaves_like "has a titled action link" do
        let(:link) { "copy" }
        let(:href) { work_package_path(work_package, "copy") }
        let(:permission) { :add_work_packages }
        let(:title) { "Copy work package '#{work_package.subject}'" }
      end

      context "in semantic mode",
              with_settings: { work_packages_identifier: "semantic" } do
        let(:work_package) { build_stubbed(:work_package, identifier: "PROJ-7", project: workspace) }

        it_behaves_like "has a titled action link" do
          let(:link) { "copy" }
          let(:href) { "/work_packages/#{work_package.display_id}/copy" }
          let(:permission) { :add_work_packages }
          let(:title) { "Copy work package '#{work_package.subject}'" }
        end
      end
    end

    describe "pdf" do
      it_behaves_like "has a titled action link" do
        let(:link) { "pdf" }
        let(:permission) { :export_work_packages }
        let(:href) { "/work_packages/#{work_package.id}.pdf" }
        let(:title) { "Export as PDF" }
      end
    end

    describe "exportPdf" do
      it_behaves_like "has a titled action link" do
        let(:link) { "exportPdf" }
        let(:permission) { :export_work_packages }
        let(:href) { api_v3_paths.work_package_pdf(work_package.id) }
        let(:title) { "Export as PDF" }
      end
    end

    describe "atom" do
      context "with feeds enabled", with_settings: { feeds_enabled?: true } do
        it_behaves_like "has a titled action link" do
          let(:link) { "atom" }
          let(:permission) { :export_work_packages }
          let(:href) { "/work_packages/#{work_package.id}.atom" }
          let(:title) { "Atom feed" }
        end
      end

      context "with feeds disabled", with_settings: { feeds_enabled?: false } do
        let(:permissions) { all_permissions + [:export_work_packages] }

        it_behaves_like "has no link" do
          let(:link) { "atom" }
        end
      end
    end

    describe "markdown" do
      it_behaves_like "has a titled link" do
        let(:link) { "markdown" }
        let(:href) { "/work_packages/#{work_package.id}.md" }
        let(:title) { "Markdown version" }
      end

      it "has the Markdown media type" do
        expect(subject).to be_json_eql("text/markdown".to_json).at_path("_links/markdown/type")
      end
    end

    # The HAL contract surface stays numeric in semantic mode so clients
    # can correlate work packages by comparing href strings (one
    # resource's `self` === another's `parent`, etc.). Auxiliary
    # endpoints (`pdf`, `generate_pdf`, `atom`, `markdown`) follow the same convention.
    context "with semantic identifier mode active",
            with_settings: { work_packages_identifier: "semantic", feeds_enabled?: true } do
      let(:work_package) { build_stubbed(:work_package, identifier: "PROJ-7", project: workspace) }
      let(:permissions) { all_permissions + [:export_work_packages] }

      it "self href stays numeric" do
        expect(subject).to be_json_eql("/api/v3/work_packages/#{work_package.id}".to_json)
                             .at_path("_links/self/href")
      end

      it "pdf href stays numeric" do
        expect(subject).to be_json_eql("/work_packages/#{work_package.id}.pdf".to_json)
                             .at_path("_links/pdf/href")
      end

      it "generate_pdf href stays numeric" do
        expect(subject).to be_json_eql("/work_packages/#{work_package.id}/generate_pdf_dialog".to_json)
                             .at_path("_links/generate_pdf/href")
      end

      it "atom href stays numeric" do
        expect(subject).to be_json_eql("/work_packages/#{work_package.id}.atom".to_json)
                             .at_path("_links/atom/href")
      end

      it "markdown href stays numeric" do
        expect(subject).to be_json_eql("/work_packages/#{work_package.id}.md".to_json)
                             .at_path("_links/markdown/href")
      end
    end

    describe "changeParent" do
      it_behaves_like "has a titled action link" do
        let(:link) { "changeParent" }
        let(:href) { api_v3_paths.work_package(work_package.id) }
        let(:permission) { :manage_subtasks }
        let(:title) { "Change parent of #{work_package.subject}" }
        let(:method) { :patch }
      end
    end

    describe "availableWatchers" do
      it_behaves_like "has an untitled action link" do
        let(:link) { "availableWatchers" }
        let(:href) { api_v3_paths.available_watchers(work_package.id) }
        let(:permission) { :add_work_package_watchers }
      end
    end

    describe "customField" do
      let(:available_custom_fields) { [custom_field] }
      let(:custom_field_values) { [build_stubbed(:custom_value, custom_field:, value:)] }

      context "with format weighted item list" do
        let(:custom_field) { build_stubbed(:weighted_item_list_wp_custom_field) }
        let(:weighted_item) do
          create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "TIE Fighter", weight: 16.7)
        end
        let(:value) { weighted_item.id }

        it_behaves_like "has a titled link" do
          let(:link) { "customField#{custom_field.id}" }
          let(:href) { "/api/v3/custom_field_items/#{weighted_item.id}" }
          let(:title) { "TIE Fighter (16.7)" }
        end
      end

      context "with format hierarchy" do
        let(:custom_field) { build_stubbed(:hierarchy_wp_custom_field) }
        let(:item) do
          create(:hierarchy_item, parent: custom_field.hierarchy_root, label: "TIE Fighter", short: "TF")
        end
        let(:value) { item.id }

        it_behaves_like "has a titled link" do
          let(:link) { "customField#{custom_field.id}" }
          let(:href) { "/api/v3/custom_field_items/#{item.id}" }
          let(:title) { "TIE Fighter (TF)" }
        end
      end
    end

    describe "configureForm" do
      context "when not admin" do
        it_behaves_like "has no link" do
          let(:link) { "configureForm" }
        end
      end

      context "when admin" do
        let(:current_user) { build_stubbed(:admin) }
        # A stubbed type carries no base variant, and the link addresses the variant in force.
        let(:type) { create(:type) }
        let(:workspace) { create(:project, types: [type]) }
        let(:work_package) { create(:work_package, project: workspace, type:) }

        it_behaves_like "has a titled link" do
          let(:link) { "configureForm" }
          let(:href) { edit_type_form_configuration_path(work_package.type_id) }
          let(:title) { "Configure form" }
        end

        context "when the project applies a variant of the type" do
          let(:variant) { create(:type_variant, type: create(:type), variant_name: "Mobile") }
          let(:workspace) { create(:project, types: [variant]) }
          let(:work_package) { create(:work_package, project: workspace, type: variant.type) }

          it "points at the configuration in force rather than the type's own" do
            expect(generated)
              .to be_json_eql(edit_variant_form_configuration_path(variant.project, variant).to_json)
                    .at_path("_links/configureForm/href")
          end

          context "when the project owns that variant" do
            before { variant.update!(project: workspace) }

            it "addresses it through the owning project" do
              href = "/projects/#{workspace.identifier}/settings/work_packages" \
                     "/types/#{variant.type_id}/variants/#{variant.id}/form_configuration/edit"

              expect(generated).to be_json_eql(href.to_json).at_path("_links/configureForm/href")
            end
          end
        end
      end

      context "when allowed to manage the project's own variants" do
        let(:permissions) { all_permissions + [:manage_project_variants] }
        let(:variant) { create(:type_variant, type: create(:type), variant_name: "Mobile") }
        let(:workspace) { create(:project, types: [variant]) }
        let(:work_package) { create(:work_package, project: workspace, type: variant.type) }

        context "when the project owns the applied variant" do
          before { variant.update!(project: workspace) }

          it_behaves_like "has a titled link" do
            let(:link) { "configureForm" }
            let(:href) { edit_variant_form_configuration_path(variant.project, variant) }
            let(:title) { "Configure form" }
          end
        end

        # The type-level URL these resolve to is administration's alone, so a link would only 403.
        context "when the applied variant belongs to no project" do
          it_behaves_like "has no link" do
            let(:link) { "configureForm" }
          end
        end
      end
    end

    describe "customActions" do
      it "has a collection of customActions" do
        unassign_action = build_stubbed(:automation, :with_button_trigger,
                                        actions: [Automations::Actions::AssignedTo.new],
                                        name: "Unassign")
        allow(work_package)
          .to receive(:automations)
                .and_return([unassign_action])

        expected = [
          {
            href: api_v3_paths.custom_action(unassign_action.id),
            title: unassign_action.name
          }
        ]

        expect(subject)
          .to be_json_eql(expected.to_json)
                .at_path("_links/customActions")
      end
    end
  end

  describe "_embedded" do
    it { is_expected.to have_json_type(Object).at_path("_embedded") }

    describe "status" do
      it { is_expected.to have_json_path("_embedded/status") }

      it { is_expected.to be_json_eql("Status".to_json).at_path("_embedded/status/_type") }

      it { is_expected.to be_json_eql(status.name.to_json).at_path("_embedded/status/name") }

      it {
        expect(subject).to be_json_eql(status.closed?.to_json).at_path("_embedded/status/isClosed")
      }
    end

    describe "activities" do
      it "is not embedded" do
        expect(subject).not_to have_json_path("_embedded/activities")
      end
    end

    describe "relations" do
      let(:relation) do
        build_stubbed(:relation,
                      from: work_package)
      end

      before do
        scope = double(ActiveRecord::Relation, # rubocop:disable RSpec/VerifiedDoubles
                       visible: instance_double(ActiveRecord::Relation,
                                                includes: [relation]))

        allow(work_package)
          .to receive(:relations)
                .and_return(scope)
      end

      it "embeds a collection" do
        expect(subject)
          .to be_json_eql("Collection".to_json)
                .at_path("_embedded/relations/_type")
      end

      it "embeds with an href containing the work_package" do
        expect(subject)
          .to be_json_eql(api_v3_paths.work_package_relations(work_package.id).to_json)
                .at_path("_embedded/relations/_links/self/href")
      end

      it "embeds the visible relations" do
        expect(subject)
          .to be_json_eql(1.to_json)
                .at_path("_embedded/relations/total")

        expect(subject)
          .to be_json_eql(api_v3_paths.relation(relation.id).to_json)
                .at_path("_embedded/relations/_embedded/elements/0/_links/self/href")
      end
    end

    describe "fileLinks",
             skip: "test setup broken - remove embedding with https://community.openproject.org/wp/59468" do
      let(:storage) { build_stubbed(:nextcloud_storage) }
      let(:file_link) { build_stubbed(:file_link, storage:, container: work_package) }

      before do
        allow(work_package).to receive(:file_links).and_return([file_link])
      end

      it "embeds a collection" do
        expect(subject)
          .to be_json_eql("Collection".to_json)
                .at_path("_embedded/fileLinks/_type")
      end

      it "embeds with an href containing the work_package" do
        expect(subject)
          .to be_json_eql(api_v3_paths.file_links(work_package.id).to_json)
                .at_path("_embedded/fileLinks/_links/self/href")
      end

      it "embeds the visible file links" do
        expect(subject)
          .to be_json_eql(1.to_json)
                .at_path("_embedded/fileLinks/total")

        expect(subject)
          .to be_json_eql(api_v3_paths.file_link(file_link.id).to_json)
                .at_path("_embedded/fileLinks/_embedded/elements/0/_links/self/href")
      end
    end

    describe "customActions" do
      it "has an array of customActions" do
        unassign_action = build_stubbed(:automation, :with_button_trigger,
                                        actions: [Automations::Actions::AssignedTo.new],
                                        name: "Unassign")
        allow(work_package)
          .to receive(:automations)
                .and_return([unassign_action])

        expect(subject)
          .to be_json_eql("Unassign".to_json)
                .at_path("_embedded/customActions/0/name")
      end
    end

    describe "project" do
      it_behaves_like "has workspace embedded"
    end

    describe "projectPhase" do
      let(:embedded_path) { "_embedded/projectPhase" }
      let(:embedded_resource) { project_phase_definition }
      let(:embedded_resource_type) { "ProjectPhase" }

      context "with a phase being set" do
        it_behaves_like "has the resource embedded"
      end

      context "without a phase being set" do
        before do
          work_package.project_phase_definition = nil
        end

        it_behaves_like "has the resource not embedded"
      end

      context "with the phase not existing in the project" do
        let(:project_phases) { [other_project_phase] }

        it_behaves_like "has the resource not embedded"
      end

      context "with the phase being inactive in the project" do
        let(:project_phase) { build_stubbed(:project_phase, active: false, definition: project_phase_definition) }

        it_behaves_like "has the resource not embedded"
      end

      context "without the user being allowed to see the reference" do
        let(:permissions) { all_permissions - [:view_project_phases] }

        it_behaves_like "has the resource not embedded"
      end
    end

    context "when passing timestamps" do
      let(:timestamps) { [Timestamp.new(baseline_time), Timestamp.now] }
      let(:baseline_time) { Time.zone.parse("2022-01-01") }
      let(:work_package) do
        create(:work_package,
               subject: "The current work package",
               assigned_to: current_user,
               project: workspace,
               journals: {
                 baseline_time - 1.day => { subject: "The original work package" },
                 1.day.ago => {}
               })
      end
      let(:workspace) { create(:project) }

      current_user do
        create(:user,
               firstname: "user",
               lastname: "1",
               member_with_permissions: { workspace => %i[view_work_packages view_file_links] })
      end

      before do
        # Usually the eager loading wrapper is mocked
        # in spec/support/api/v3/work_packages/work_package_representer_eager_loading.rb.
        # However, I feel more comfortable if we test the real thing here.
        #
        allow(API::V3::WorkPackages::WorkPackageEagerLoadingWrapper)
          .to receive(:wrap_one)
                .and_call_original
      end

      describe "attributesByTimestamp" do
        it "has an array" do
          expect(JSON.parse(subject)["_embedded"]["attributesByTimestamp"]).to be_an Array
        end

        it "has the historic attributes for each timestamp when they differ from the current attributes" do
          expect(subject)
            .to be_json_eql("The original work package".to_json)
                  .at_path("_embedded/attributesByTimestamp/0/subject")
        end

        it "skips the historic attributes when they are the same as the current attributes" do
          expect(subject)
            .to have_json_path("_embedded/attributesByTimestamp/1")
          expect(subject)
            .not_to have_json_path("_embedded/attributesByTimestamp/1/subject")
        end

        it "has a link to the work package at the timestamp" do
          expect(subject)
            .to be_json_eql(api_v3_paths.work_package(work_package.id, timestamps: [timestamps[0]]).to_json)
                  .at_path("_embedded/attributesByTimestamp/0/_links/self/href")
          expect(subject)
            .to be_json_eql(api_v3_paths.work_package(work_package.id, timestamps: [timestamps[1]]).to_json)
                  .at_path("_embedded/attributesByTimestamp/1/_links/self/href")
        end

        it "has no information about whether the work package matches the query filters at the timestamp " \
           "because there are no filters without a query" do
          expect(subject)
            .not_to have_json_path("_embedded/attributesByTimestamp/0/_meta/matchesFilters")
          expect(subject)
            .not_to have_json_path("_embedded/attributesByTimestamp/1/_meta/matchesFilters")
        end
      end

      describe "_meta" do
        describe "matchesFilters" do
          it "does not have this meta field without a query given" do
            expect(subject)
              .not_to have_json_path("_meta/matchesFilters")
          end
        end

        context "with excluded properties" do
          let(:excludes) { { "description" => {} } }

          it "signals the excluded properties next to the timestamp meta" do
            expect(subject).to be_json_eql(%w[description].to_json).at_path("_meta/excluded")
            expect(subject).to be_json_eql(timestamps.last.to_s.to_json).at_path("_meta/timestamp")
          end
        end
      end

      describe "update links" do
        context "when the last timestamp is the current one" do
          let(:timestamps) { [Timestamp.new(1.week.ago), Timestamp.now] }

          it_behaves_like "has an untitled link" do
            let(:link) { "update" }
            let(:href) { api_v3_paths.work_package_form(work_package.id) }
          end

          it_behaves_like "has an untitled link" do
            let(:link) { "updateImmediately" }
            let(:href) { api_v3_paths.work_package(work_package.id) }
          end
        end

        context "when the last timestamp is historic" do
          let(:timestamps) { [Timestamp.new(1.week.ago)] }

          it_behaves_like "has no link" do
            let(:link) { "update" }
          end

          it_behaves_like "has no link" do
            let(:link) { "updateImmediately" }
          end
        end

        context "when both timestamps are historic" do
          let(:timestamps) { [Timestamp.new(2.weeks.ago), Timestamp.new(1.week.ago)] }

          it_behaves_like "has no link" do
            let(:link) { "update" }
          end

          it_behaves_like "has no link" do
            let(:link) { "updateImmediately" }
          end
        end

        context "when just rendered without timestamps" do
          before do
            described_class
              .create(work_package, current_user:, embed_links:, timestamps: [], query: nil)
              .to_json
          end

          let(:timestamps) { [Timestamp.new(1.hour.ago)] }

          it_behaves_like "has no link" do
            let(:link) { "update" }
          end

          it_behaves_like "has no link" do
            let(:link) { "updateImmediately" }
          end
        end

        context "when just rendered with timestamps" do
          before do
            described_class
              .create(work_package, current_user:, embed_links:, timestamps: [Timestamp.new(1.hour.ago)], query: nil)
              .to_json
          end

          let(:timestamps) { [] }

          it_behaves_like "has an untitled link" do
            let(:link) { "update" }
            let(:href) { api_v3_paths.work_package_form(work_package.id) }
          end

          it_behaves_like "has an untitled link" do
            let(:link) { "updateImmediately" }
            let(:href) { api_v3_paths.work_package(work_package.id) }
          end
        end
      end

      context "when passing a query" do
        let(:search_term) { "original" }
        let(:query) do
          build(:query, user: current_user, project: nil).tap do |query|
            query.filters.clear
            query.add_filter "subject", "~", search_term
            query.timestamps = timestamps
          end
        end

        describe "attributesByTimestamp", with_ee: %i[baseline_comparison] do
          it "states whether the work package matches the query filters at the timestamp" do
            expect(subject)
              .to be_json_eql(true.to_json)
                    .at_path("_embedded/attributesByTimestamp/0/_meta/matchesFilters")
            expect(subject)
              .to be_json_eql(false.to_json)
                    .at_path("_embedded/attributesByTimestamp/1/_meta/matchesFilters")
          end
        end

        describe "_links" do
          it_behaves_like "has a titled link" do
            let(:link) { "self" }
            let(:href) { api_v3_paths.work_package(work_package.id, timestamps:) }
            let(:title) { work_package.name }
          end

          context "when changing timestamps it updates the link" do
            it_behaves_like "has a titled link" do
              before do
                representer.to_json
                representer.timestamps = []
              end

              let(:link) { "self" }
              let(:href) { api_v3_paths.work_package(work_package.id) }
              let(:title) { work_package.name }
            end
          end
        end

        describe "_meta" do
          describe "matchesFilters" do
            it "states whether the work package matches the query filters at the last timestamp" do
              # If this value is false, it means that the work package has been found by the query
              # at another of the given timestamps, e.g. the baseline timestamp.
              expect(subject)
                .to be_json_eql(false.to_json)
                      .at_path("_meta/matchesFilters")
            end
          end
        end
      end
    end
  end

  describe "caching" do
    it "is based on the representer's cache_key" do
      allow(OpenProject::Cache)
        .to receive(:fetch)
              .and_return({ _links: {} }.to_json)

      allow(OpenProject::Cache)
        .to receive(:fetch)
              .with(representer.json_cache_key)
              .and_call_original

      representer.to_json

      expect(OpenProject::Cache)
        .to have_received(:fetch).with(representer.json_cache_key)
    end

    context "with an admin-only custom field" do
      let(:admin) { build_stubbed(:admin) }
      let(:public_custom_field) { build_stubbed(:string_wp_custom_field) }
      let(:admin_only_custom_field) { build_stubbed(:string_wp_custom_field, admin_only: true) }
      let(:available_custom_fields) { [public_custom_field, admin_only_custom_field] }
      let(:custom_field_values) do
        [
          build_stubbed(:custom_value, custom_field: public_custom_field, value: "public value"),
          build_stubbed(:custom_value, custom_field: admin_only_custom_field, value: "admin-only value")
        ]
      end
      let(:admin_representer) { described_class.create(work_package, current_user: admin, embed_links:) }

      context "when an admin's response is cached before a non-admin reads it" do
        before do
          admin_representer.to_json
        end

        it "does not disclose the admin-only custom field to the non-admin" do
          expect(subject).not_to have_json_path(admin_only_custom_field.attribute_name(:camel_case))
          expect(subject).not_to include("admin-only value")
        end

        it "renders the public custom field to the non-admin" do
          expect(subject)
            .to be_json_eql("public value".to_json)
                  .at_path(public_custom_field.attribute_name(:camel_case))
        end
      end

      context "when a non-admin's response is cached before an admin reads it" do
        before do
          representer.to_json
        end

        it "renders the admin-only custom field to the admin" do
          expect(admin_representer.to_json)
            .to be_json_eql("admin-only value".to_json)
                  .at_path(admin_only_custom_field.attribute_name(:camel_case))
        end
      end
    end

    describe "#json_cache_key" do
      let(:category) { build_stubbed(:category) }
      let(:assigned_to) { build_stubbed(:user) }
      let(:responsible) { build_stubbed(:user) }

      before do
        work_package.category = category
        work_package.assigned_to = assigned_to
        work_package.responsible = responsible
      end

      it "includes the name of the representer class" do
        expect(representer.json_cache_key)
          .to include("API", "V3", "WorkPackages", "WorkPackageRepresenter")
      end

      it "changes when the locale changes" do
        expect(
          I18n.with_locale(:fr) { representer.json_cache_key }
        ).not_to eq(representer.json_cache_key)
      end

      it "changes when the feeds_enabled? setting is switched" do
        expect do
          allow(Setting)
            .to receive(:feeds_enabled?)
                  .and_return(!Setting.feeds_enabled?)
        end.to change(representer, :json_cache_key)
      end

      it "changes when the work_package_done_ratio setting is changes" do
        expect do
          allow(Setting)
            .to receive(:work_package_done_ratio)
                  .and_return("status")
        end.to change(representer, :json_cache_key)
      end

      it "changes when the work_package is updated" do
        expect do
          work_package.updated_at = 20.seconds.from_now
        end.to change(representer, :json_cache_key)
      end

      it "changes when the work package identifier mode is toggled" do
        # Without this, JSON rendered while in classic mode keeps serving
        # numeric `displayId` values after an admin switches to semantic mode,
        # because nothing else in the cache key reflects the setting flip.
        with_settings(work_packages_identifier: "classic")
        classic_key = representer.json_cache_key

        with_settings(work_packages_identifier: "semantic")
        semantic_key = representer.json_cache_key

        expect(semantic_key).not_to eq(classic_key)
      end

      it "changes when multiple versions is toggled" do
        with_settings(work_package_multiple_versions: false)
        single_version_key = representer.json_cache_key

        with_settings(work_package_multiple_versions: true)
        multiple_versions_key = representer.json_cache_key

        expect(multiple_versions_key).not_to eq(single_version_key)
      end

      it "factors in the eager loaded cache_checksum" do
        without_partial_double_verification do
          allow(work_package)
            .to receive(:cache_checksum)
                  .and_return(srand)

          representer.json_cache_key

          expect(work_package)
            .to have_received(:cache_checksum)
        end
      end
    end
  end

  describe "property exclusion" do
    describe "sanity check" do
      let(:excludes) { nil }

      it "has description nor hasProjectAttributes property" do
        expect(subject).to have_json_path("description")
        expect(subject).to have_json_path("hasProjectAttributes")
      end

      it "signals no excluded properties" do
        expect(subject).not_to have_json_path("_meta")
      end
    end

    context "with exclusion defined" do
      let(:excludes) { { "description" => {}, "spent_time" => {}, "done_ratio" => {}, "not_a_property" => {} } }

      it "has no description nor hasProjectAttributes property" do
        expect(subject).not_to have_json_path("description")
        expect(subject).not_to have_json_path("spentTime")
        expect(subject).not_to have_json_path("percentageDone")
      end

      it "signals the excluded properties by their API names" do
        expect(subject).to be_json_eql(%w[description spentTime percentageDone].to_json).at_path("_meta/excluded")
      end
    end

    context "with @formattable exclusion" do
      let(:excludes) { { "@formattable" => {} } }

      it "has no formattable properties" do
        expect(subject).not_to have_json_path("description")
      end

      it "signals the excluded formattable properties" do
        expect(subject).to be_json_eql(%w[description].to_json).at_path("_meta/excluded")
      end
    end

    describe "caching" do
      it "changes cache key with excludes" do
        without_excludes = described_class.create(work_package, current_user:, embed_links:, timestamps:, query:)
        with_excludes = described_class.create(work_package, current_user:, embed_links:, timestamps:, query:,
                                                             excludes: { "description" => {} })

        expect(without_excludes.json_cache_key).not_to eq(with_excludes.json_cache_key)
      end

      it "doesn't changes cache key with excludes of uncachable properties" do
        with_uncachable_property = described_class.create(work_package, current_user:, embed_links:, timestamps:, query:,
                                                                        excludes: {
                                                                          "description" => {},
                                                                          "has_project_attributes" => {}
                                                                        })
        no_uncachable_property = described_class.create(work_package, current_user:, embed_links:, timestamps:, query:,
                                                                      excludes: { "description" => {} })

        expect(with_uncachable_property.json_cache_key).to eq(no_uncachable_property.json_cache_key)
      end

      it "doesn't changes cache key with excludes with duplicated properties" do
        with_dupe_property = described_class.create(work_package, current_user:, embed_links:, timestamps:, query:,
                                                                  excludes: {
                                                                    "description" => {},
                                                                    "@formattable" => {}
                                                                  })
        no_dupe_property = described_class.create(work_package, current_user:, embed_links:, timestamps:, query:,
                                                                excludes: { "description" => {} })

        expect(with_dupe_property.json_cache_key).to eq(no_dupe_property.json_cache_key)
      end

      it "doesn't changes cache key with excludes of unknown properties" do
        with_unknown_property = described_class.create(work_package, current_user:, embed_links:, timestamps:, query:,
                                                                     excludes: {
                                                                       "description" => {},
                                                                       "i_do_not_exist" => {}
                                                                     })
        no_unknown_property = described_class.create(work_package, current_user:, embed_links:, timestamps:, query:,
                                                                   excludes: { "description" => {} })

        expect(with_unknown_property.json_cache_key).to eq(no_unknown_property.json_cache_key)
      end
    end
  end
end

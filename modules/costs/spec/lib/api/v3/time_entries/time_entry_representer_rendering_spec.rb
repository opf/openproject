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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe API::V3::TimeEntries::TimeEntryRepresenter, "rendering" do
  include API::V3::Utilities::PathHelper

  let(:time_entry) do
    build_stubbed(:time_entry,
                  comments: "blubs",
                  spent_on: Date.today,
                  created_at: DateTime.now - 6.hours,
                  updated_at: DateTime.now - 3.hours,
                  hours:,
                  activity:,
                  project: workspace,
                  entity: work_package,
                  user:)
  end
  let(:workspace) { build_stubbed(:project) }
  let(:work_package) { build_stubbed(:work_package, project: workspace || build_stubbed(:project)) }
  let(:meeting) { build_stubbed(:meeting, project: workspace) }
  let(:activity) { build_stubbed(:time_entry_activity) }
  let(:user) { build_stubbed(:user) }
  let(:current_user) { user }
  let(:hours) { 5 }
  let(:embed_links) { true }
  let(:permissions) do
    [:edit_time_entries]
  end
  let(:work_package_visible) { true }
  let(:meeting_visible) { true }
  let(:representer) do
    described_class.create(time_entry, current_user:, embed_links:)
  end

  subject(:generated) { representer.to_json }

  before do
    mock_permissions_for(current_user) do |mock|
      mock.allow_in_project *permissions, project: workspace if workspace
      mock.allow_in_project :view_work_packages, project: workspace if work_package_visible && workspace
      mock.allow_in_project :view_meetings, project: workspace if meeting_visible && workspace
    end

    allow(time_entry)
      .to receive(:available_custom_fields)
      .and_return([])
  end

  it "fulfills the documented schema" do
    expect(generated).to match_json_schema.from_docs("time_entry_model")
  end

  include_context "eager loaded work package representer"

  describe "_links" do
    it_behaves_like "has an untitled link" do
      let(:link) { "self" }
      let(:href) { api_v3_paths.time_entry time_entry.id }
    end

    describe "project" do
      it_behaves_like "has workspace linked"
    end

    context "with a time entry logged on a work package" do
      it_behaves_like "has a titled link" do
        let(:link) { "entity" }
        let(:href) { api_v3_paths.work_package work_package.id }
        let(:title) { work_package.subject }
      end

      it_behaves_like "has a titled link" do
        let(:link) { "workPackage" }
        let(:href) { api_v3_paths.work_package work_package.id }
        let(:title) { work_package.subject }
      end

      it "includes displayId in the entity link (classic mode numeric id)" do
        expect(subject)
          .to be_json_eql(work_package.display_id.to_s.to_json)
          .at_path("_links/entity/displayId")
      end

      context "with semantic identifier mode active",
              with_settings: { work_packages_identifier: "semantic" } do
        let(:work_package) { build_stubbed(:work_package, identifier: "PROJ-42", project: workspace) }

        it "includes the semantic displayId in the entity link" do
          expect(subject)
            .to be_json_eql("PROJ-42".to_json)
            .at_path("_links/entity/displayId")
        end
      end
    end

    context "with a time entry logged on a work package not visible to the user" do
      let(:work_package_visible) { false }

      it_behaves_like "has a titled link" do
        let(:link) { "entity" }
        let(:href) { API::V3::URN_UNDISCLOSED }
        let(:title) { I18n.t(:"api_v3.undisclosed.workPackage") }
      end

      it_behaves_like "has a titled link" do
        let(:link) { "workPackage" }
        let(:href) { API::V3::URN_UNDISCLOSED }
        let(:title) { I18n.t(:"api_v3.undisclosed.workPackage") }
      end

      it "does not disclose the work package displayId" do
        expect(subject).not_to have_json_path("_links/entity/displayId")
      end

      it "does not embed the work package subject or attributes" do
        expect(subject).not_to have_json_path("_embedded/entity")
        expect(subject).not_to have_json_path("_embedded/workPackage")
      end
    end

    context "with a time entry logged on a meeting" do
      before do
        time_entry.entity = meeting
      end

      it_behaves_like "has a titled link" do
        let(:link) { "entity" }
        let(:href) { api_v3_paths.meeting meeting.id }
        let(:title) { meeting.title }
      end

      it_behaves_like "has no link" do
        let(:link) { "workPackage" }
      end

      it "does not include displayId in the entity link" do
        expect(subject).not_to have_json_path("_links/entity/displayId")
      end
    end

    context "with a time entry logged on a meeting not visible to the user" do
      let(:meeting_visible) { false }

      before do
        time_entry.entity = meeting
      end

      it_behaves_like "has a titled link" do
        let(:link) { "entity" }
        let(:href) { API::V3::URN_UNDISCLOSED }
        let(:title) { I18n.t(:"api_v3.undisclosed.workPackage") }
      end

      it "does not embed the meeting" do
        expect(subject).not_to have_json_path("_embedded/entity")
      end
    end

    it_behaves_like "has a titled link" do
      let(:link) { "user" }
      let(:href) { api_v3_paths.user user.id }
      let(:title) { user.name }
    end

    it_behaves_like "has a titled link" do
      let(:link) { "activity" }
      let(:href) { api_v3_paths.time_entries_activity activity.id }
      let(:title) { activity.name }
    end

    it_behaves_like "has an untitled link" do
      let(:link) { "schema" }
      let(:href) { api_v3_paths.time_entry_schema }
    end

    context "custom value" do
      let(:custom_field) do
        build_stubbed(:time_entry_custom_field, :user)
      end
      let(:custom_value) do
        instance_double(CustomValue,
                        custom_field:,
                        customized: time_entry,
                        value: "1",
                        value_changed?: false,
                        typed_value: user)
      end
      let(:user) do
        build_stubbed(:user)
      end

      before do
        allow(time_entry)
          .to receive(:available_custom_fields)
          .and_return([custom_field])

        allow(time_entry)
          .to receive(custom_field.attribute_getter)
          .and_return(user)

        allow(time_entry)
          .to receive(:custom_value_for)
          .with(custom_field)
          .and_return(custom_value)
      end

      it "has the user linked" do
        expect(subject)
          .to be_json_eql(api_v3_paths.user(custom_value.value).to_json)
          .at_path("_links/customField#{custom_field.id}/href")
      end
    end

    context "when allowed to update" do
      it_behaves_like "has an untitled link" do
        let(:link) { "updateImmediately" }
        let(:href) { api_v3_paths.time_entry(time_entry.id) }
        let(:method) { :patch }
      end

      it_behaves_like "has an untitled link" do
        let(:link) { "update" }
        let(:href) { api_v3_paths.time_entry_form(time_entry.id) }
        let(:method) { :post }
      end

      it_behaves_like "has an untitled link" do
        let(:link) { "delete" }
        let(:href) { api_v3_paths.time_entry(time_entry.id) }
        let(:method) { :delete }
      end
    end

    context "when not allowed to update" do
      let(:permissions) { [] }

      it_behaves_like "has no link" do
        let(:link) { "updateImmediately" }
      end

      it_behaves_like "has no link" do
        let(:link) { "update" }
      end

      it_behaves_like "has no link" do
        let(:link) { "delete" }
      end
    end

    context "when allowed to edit own and it is own" do
      let(:permissions) { [:edit_own_time_entries] }

      it_behaves_like "has an untitled link" do
        let(:link) { "updateImmediately" }
        let(:href) { api_v3_paths.time_entry(time_entry.id) }
        let(:method) { :patch }
      end

      it_behaves_like "has an untitled link" do
        let(:link) { "delete" }
        let(:href) { api_v3_paths.time_entry(time_entry.id) }
        let(:method) { :delete }
      end
    end

    context "when allowed to edit own and it is not own" do
      let(:permissions) { [:edit_own_time_entries] }
      let(:current_user) { build_stubbed(:user) }

      it_behaves_like "has no link" do
        let(:link) { "updateImmediately" }
      end

      it_behaves_like "has no link" do
        let(:link) { "delete" }
      end
    end
  end

  describe "properties" do
    it_behaves_like "property", :_type do
      let(:value) { "TimeEntry" }
    end

    it_behaves_like "property", :id do
      let(:value) { time_entry.id }
    end

    it_behaves_like "formattable property", :comment do
      let(:value) { time_entry.comments }
    end

    context "with an empty comment" do
      let(:time_entry) { build_stubbed(:time_entry) }

      it_behaves_like "formattable property", :comment do
        let(:value) { time_entry.comments }
      end
    end

    it_behaves_like "date property", :spentOn do
      let(:value) { time_entry.spent_on }
    end

    context "hours" do
      it_behaves_like "property", :hours do
        let(:value) { "PT5H" }
      end

      context "if hours are nil" do
        let(:hours) { nil }

        it_behaves_like "property", :hours do
          let(:value) { nil }
        end
      end
    end

    it_behaves_like "datetime property", :createdAt do
      let(:value) { time_entry.created_at }
    end

    it_behaves_like "datetime property", :updatedAt do
      let(:value) { time_entry.updated_at }
    end

    context "custom value" do
      let(:custom_field) { build_stubbed(:time_entry_custom_field) }
      let(:custom_value) do
        CustomValue.new(custom_field:,
                        value: "1234",
                        customized: time_entry)
      end

      before do
        allow(time_entry)
          .to receive(:available_custom_fields)
          .and_return([custom_field])

        allow(time_entry)
          .to receive(custom_field.attribute_getter)
          .and_return(custom_value.value)
      end

      it "has property for the custom field" do
        expected = {
          format: "markdown",
          html: "<p class=\"op-uc-p\">#{custom_value.value}</p>",
          raw: custom_value.value
        }

        expect(subject)
          .to be_json_eql(expected.to_json)
          .at_path("customField#{custom_field.id}")
      end
    end
  end

  describe "_embedded" do
    describe "project" do
      it_behaves_like "has workspace embedded"
    end
  end
end

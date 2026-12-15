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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"
require "rack/test"

RSpec.describe "API v3 time_entry resource" do
  include Rack::Test::Methods
  include API::V3::Utilities::PathHelper

  let(:current_user) do
    create(:user, member_with_roles: { project => role })
  end
  let(:time_entry) do
    create(:time_entry, project:, entity: work_package, user: current_user)
  end
  let(:other_time_entry) do
    create(:time_entry, project:, entity: work_package, user: other_user)
  end
  let(:other_user) do
    create(:user, member_with_roles: { project => role })
  end
  let(:invisible_time_entry) do
    create(:time_entry, project: other_project, entity: other_work_package, user: other_user)
  end
  let(:project) { work_package.project }
  let(:work_package) { create(:work_package) }
  let(:other_work_package) { create(:work_package) }
  let(:other_project) { other_work_package.project }
  let(:role) { create(:project_role, permissions:) }
  let(:permissions) { %i(view_time_entries view_work_packages) }
  let(:custom_field) { create(:time_entry_custom_field) }
  let(:custom_value) do
    CustomValue.create(custom_field:,
                       value: "1234",
                       customized: time_entry)
  end
  let(:activity) do
    create(:time_entry_activity)
  end

  subject(:response) { last_response }

  before do
    login_as(current_user)

    OpenProject::Cache.clear
  end

  describe "GET api/v3/time_entries" do
    let(:path) { api_v3_paths.time_entries }

    context "without params" do
      before do
        time_entry
        invisible_time_entry
        custom_value

        get path
      end

      it "responds 200 OK" do
        expect(subject.status).to eq(200)
      end

      it "returns a collection of time entries containing only the visible time entries" do
        expect(subject.body)
          .to be_json_eql("Collection".to_json)
          .at_path("_type")

        expect(subject.body)
          .to be_json_eql("1")
          .at_path("total")

        expect(subject.body)
          .to be_json_eql(time_entry.id.to_json)
          .at_path("_embedded/elements/0/id")

        expect(subject.body)
          .to be_json_eql(custom_value.value.to_json)
          .at_path("_embedded/elements/0/customField#{custom_field.id}/raw")
      end
    end

    context "with pageSize, offset and sortBy" do
      let(:path) { "#{api_v3_paths.time_entries}?pageSize=1&offset=2&sortBy=#{[%i(id asc)].to_json}" }

      before do
        time_entry
        other_time_entry
        invisible_time_entry

        get path
      end

      it "returns a slice of the visible time entries" do
        expect(subject.body)
          .to be_json_eql("Collection".to_json)
          .at_path("_type")

        expect(subject.body)
          .to be_json_eql("2")
          .at_path("total")

        expect(subject.body)
          .to be_json_eql("1")
          .at_path("count")

        expect(subject.body)
          .to be_json_eql(other_time_entry.id.to_json)
          .at_path("_embedded/elements/0/id")
      end
    end

    context "when filtering by user" do
      let(:invisible_time_entry) do
        create(:time_entry, project: other_project, entity: other_work_package, user: other_user)
      end
      let(:path) do
        filter = [{ "user" => {
          "operator" => "=",
          "values" => [other_user.id]
        } }]

        "#{api_v3_paths.time_entries}?#{{ filters: filter.to_json }.to_query}"
      end

      before do
        time_entry
        other_time_entry
        invisible_time_entry

        get path
      end

      it "contains only the filtered time entries in the response" do
        expect(subject.body)
          .to be_json_eql("1")
          .at_path("total")

        expect(subject.body)
          .to be_json_eql(other_time_entry.id.to_json)
          .at_path("_embedded/elements/0/id")
      end
    end

    context "when filtering by work package" do
      let(:unwanted_work_package) do
        create(:work_package, project:, type: project.enabled_types.first)
      end

      let(:other_time_entry) do
        create(:time_entry, project:, entity: unwanted_work_package, user: current_user)
      end

      let(:path) do
        filter = [
          { "entity_type" => { "operator" => "=", "values" => ["WorkPackage"] } },
          { "entity_id" => { "operator" => "=", "values" => [work_package.id] } }
        ]

        "#{api_v3_paths.time_entries}?#{{ filters: filter.to_json }.to_query}"
      end

      before do
        time_entry
        other_time_entry
        invisible_time_entry

        get path
      end

      it "contains only the filtered time entries in the response" do
        expect(subject.body)
          .to be_json_eql("1")
          .at_path("total")

        expect(subject.body)
          .to be_json_eql(time_entry.id.to_json)
          .at_path("_embedded/elements/0/id")
      end
    end

    context "when filtering by project" do
      let(:other_time_entry) do
        create(:time_entry, project: other_project, entity: other_work_package, user: current_user)
      end
      let(:path) do
        filter = [
          { "project" => { "operator" => "=", "values" => [other_project.id] } }
        ]

        "#{api_v3_paths.time_entries}?#{{ filters: filter.to_json }.to_query}"
      end

      before do
        create(:member,
               roles: [role],
               project: other_project,
               user: current_user)

        time_entry
        other_time_entry

        get path
      end

      it "contains only the filtered time entries in the response" do
        expect(subject.body)
          .to be_json_eql("1")
          .at_path("total")

        expect(subject.body)
          .to be_json_eql(other_time_entry.id.to_json)
          .at_path("_embedded/elements/0/id")
      end
    end

    context "when filtering by global activity" do
      let(:activity) do
        create(:time_entry_activity)
      end
      let(:path) do
        filter = [
          {
            "activity_id" => {
              "operator" => "=",
              "values" => [activity.id]
            }
          }
        ]

        api_v3_paths.path_for(:time_entries, filters: filter, sort_by: [%w(id asc)])
      end
      let(:another_activity) do
        create(:time_entry_activity)
      end
      let!(:time_entry) do
        create(:time_entry, project:, entity: work_package, user: current_user, activity:)
      end
      let!(:other_time_entry) do
        create(:time_entry, project: other_project, entity: other_work_package, user: current_user, activity:)
      end
      let!(:another_time_entry) do
        create(:time_entry, project:, entity: work_package, user: current_user, activity: another_activity)
      end

      before do
        current_user.members.find_by(project: other_project).roles << role
        get path
      end

      it "contains only the filtered time entries in the response" do
        expect(subject.body)
          .to be_json_eql("2")
          .at_path("total")

        expect(subject.body)
          .to be_json_eql(time_entry.id.to_json)
          .at_path("_embedded/elements/0/id")

        expect(subject.body)
          .to be_json_eql(other_time_entry.id.to_json)
          .at_path("_embedded/elements/1/id")
      end
    end

    context "when adding an invalid filter" do
      let(:path) do
        filter = [{ "bogus" => {
          "operator" => "=",
          "values" => ["1"]
        } }]

        "#{api_v3_paths.time_entries}?#{{ filters: filter.to_json }.to_query}"
      end

      before do
        time_entry

        get path
      end

      it "returns an error" do
        expect(subject.status).to eq(400)

        expect(subject.body)
          .to be_json_eql("urn:openproject-org:api:v3:errors:InvalidQuery".to_json)
          .at_path("errorIdentifier")
      end
    end

    context "when start- & end-time tracking is enabled", with_settings: { allow_tracking_start_and_end_times: true } do
      context "when start and end time were tracked" do
        let!(:time_entry) do
          create(:time_entry, :with_start_and_end_time, project:, entity: work_package, user: current_user)
        end

        it "includes start and end timestamps in the API response" do
          get api_v3_paths.time_entries

          expect(subject.body)
            .to be_json_eql(time_entry.start_timestamp.utc.to_json)
            .at_path("_embedded/elements/0/startTime")

          expect(subject.body)
            .to be_json_eql(time_entry.end_timestamp.utc.to_json)
            .at_path("_embedded/elements/0/endTime")
        end
      end

      context "when start and end time were not tracked" do
        let!(:time_entry) do
          create(:time_entry, project:, entity: work_package, user: current_user)
        end

        it "returns nil as start and end timestamps in the API response" do
          get api_v3_paths.time_entries

          expect(subject.body)
            .to be_json_eql(nil.to_json)
            .at_path("_embedded/elements/0/startTime")

          expect(subject.body)
            .to be_json_eql(nil.to_json)
            .at_path("_embedded/elements/0/endTime")
        end
      end
    end

    context "when start- & end-time tracking is disabled", with_settings: { allow_tracking_start_and_end_times: false } do
      context "when start and end time were tracked" do
        let!(:time_entry) do
          create(:time_entry, :with_start_and_end_time, project:, entity: work_package, user: current_user)
        end

        it "does not include start and end time fields" do
          get api_v3_paths.time_entries

          expect(subject.body).not_to have_json_path("_embedded/elements/0/startTime")
          expect(subject.body).not_to have_json_path("_embedded/elements/0/endTime")
        end
      end

      context "when start and end time were not tracked" do
        let!(:time_entry) do
          create(:time_entry, project:, entity: work_package, user: current_user)
        end

        it "does not include start and end time fields" do
          get api_v3_paths.time_entries

          expect(subject.body).not_to have_json_path("_embedded/elements/0/startTime")
          expect(subject.body).not_to have_json_path("_embedded/elements/0/endTime")
        end
      end
    end
  end

  describe "GET /api/v3/time_entries/:id" do
    let(:path) { api_v3_paths.time_entry(time_entry.id) }

    before do
      time_entry
      custom_value

      get path
    end

    it "returns 200 OK" do
      expect(subject.status)
        .to be(200)
    end

    it "returns the time entry" do
      expect(subject.body)
        .to be_json_eql("TimeEntry".to_json)
        .at_path("_type")

      expect(subject.body)
        .to be_json_eql(time_entry.id.to_json)
        .at_path("id")

      expect(subject.body)
        .to be_json_eql(custom_value.value.to_json)
        .at_path("customField#{custom_field.id}/raw")
    end

    context "when lacking permissions" do
      let(:permissions) { [] }

      it "returns 404 NOT FOUND" do
        expect(subject.status)
          .to be(404)
      end
    end

    context "when allowed to see the time entry but not the linked work package" do
      let(:permissions) { %i(view_time_entries) }

      it "returns 200 OK" do
        expect(subject.status).to be(200)
      end

      it "does not disclose the work package subject, id or attributes" do
        expect(subject.body)
          .to be_json_eql(API::V3::URN_UNDISCLOSED.to_json)
          .at_path("_links/entity/href")

        expect(subject.body)
          .to be_json_eql(I18n.t(:"api_v3.undisclosed.workPackage").to_json)
          .at_path("_links/entity/title")

        expect(subject.body).not_to have_json_path("_links/entity/displayId")
        expect(subject.body).not_to have_json_path("_embedded/entity")
        expect(subject.body).not_to have_json_path("_embedded/workPackage")

        expect(subject.body)
          .to be_json_eql(API::V3::URN_UNDISCLOSED.to_json)
          .at_path("_links/workPackage/href")
      end
    end
  end

  describe "POST api/v3/time_entries" do
    let(:permissions) { %i(view_time_entries log_time view_work_packages) }
    let(:path) { api_v3_paths.time_entries }
    let(:params) do
      {
        _links: {
          project: {
            href: api_v3_paths.project(project.id)
          },
          activity: {
            href: api_v3_paths.time_entries_activity(activity.id)
          },
          entity: {
            href: api_v3_paths.work_package(work_package.id)
          }
        },
        hours: "PT5H",
        comment: {
          raw: "some comment"
        },
        spentOn: "2017-07-28",
        custom_field.attribute_name(:camel_case) => {
          raw: "some cf text"
        }
      }
    end
    let(:additional_setup) { -> {} }

    before do
      work_package

      additional_setup.call

      post path, params.to_json, "CONTENT_TYPE" => "application/json"
    end

    it "responds 201 CREATED" do
      expect(subject.status).to eq(201)
    end

    it "creates another time entry with the provided values" do
      expect(TimeEntry.count)
        .to be 1

      new_entry = TimeEntry.first

      expect(new_entry.user)
        .to eql current_user

      expect(new_entry.project)
        .to eql project

      expect(new_entry.activity)
        .to eql activity

      expect(new_entry.entity)
        .to eql work_package

      expect(new_entry.hours)
        .to be 5.0

      expect(new_entry.comments)
        .to eql "some comment"

      expect(new_entry.spent_on)
        .to eql Date.parse("2017-07-28")

      expect(new_entry.send(custom_field.attribute_getter))
        .to eql "some cf text"
    end

    context "when lacking permissions" do
      let(:permissions) { %i(view_time_entries view_work_packages) }

      it "returns 403" do
        expect(subject.status)
          .to be(403)
      end
    end

    context "if sending an activity the project disables" do
      let(:disable_activity) do
        TimeEntryActivitiesProject.insert({ activity_id: activity.id, project_id: project.id, active: false })
      end

      let(:additional_setup) { -> { disable_activity } }

      it "returns 422 and complains about the activity" do
        expect(subject.status)
          .to be(422)

        expect(subject.body)
          .to be_json_eql("Activity is not set to one of the allowed values.".to_json)
          .at_path("message")
      end
    end

    context "when sending invalid params" do
      let(:params) do
        {
          _links: {
            project: {
              href: api_v3_paths.project(project.id)
            },
            activity: {
              href: api_v3_paths.time_entries_activity(activity.id)
            },
            entity: {
              href: api_v3_paths.work_package(work_package.id + 1)
            }
          },
          hours: "PT5H",
          comment: "some comment",
          spentOn: "2017-07-28",
          custom_field.attribute_name(:camel_case) => {
            raw: "some cf text"
          }
        }
      end

      it "returns 422 and complains about entity being required" do
        expect(subject.status)
          .to be(422)

        expect(subject.body)
          .to be_json_eql("Logged for can't be blank.".to_json)
          .at_path("message")
      end
    end

    context "when starting an ongoing time entry with an ongoing timer already running" do
      let(:additional_setup) { -> { existing_ongoing_time_entry } }

      let(:existing_ongoing_time_entry) do
        create(:time_entry, ongoing: true, project:, entity: work_package, user: current_user)
      end

      let(:params) do
        super().merge({ ongoing: true })
      end

      it "returns 422 and remarks that another time entry is ongoing" do
        expect(subject.status)
          .to be(422)

        expect(subject.body)
          .to be_json_eql("Another timer is already running. Only one timer can be active at the same time.".to_json)
                .at_path("message")
      end
    end
  end

  describe "PATCH api/v3/time_entries/:id" do
    let(:path) { api_v3_paths.time_entry(time_entry.id) }
    let(:permissions) { %i(edit_time_entries view_time_entries view_work_packages) }

    let(:params) do
      {
        hours: "PT10H",
        activity: {
          href: api_v3_paths.time_entries_activity(activity.id)
        }
      }
    end

    let(:additional_setup) { -> {} }

    before do
      time_entry
      custom_value

      additional_setup.call

      patch path, params.to_json, "CONTENT_TYPE" => "application/json"
    end

    it "updates the time entry" do
      expect(subject.status).to eq(200)

      time_entry.reload
      expect(time_entry.hours).to eq 10

      expect(time_entry.activity).to eq activity
    end

    context "when lacking permissions" do
      let(:permissions) { %i(view_time_entries) }

      it "returns 403" do
        expect(subject.status)
          .to be(403)
      end
    end

    context "when sending back a user the current user cannot see, who is already set" do
      let(:hidden_user) { create(:user) }
      let(:time_entry) do
        create(:time_entry, project:, entity: work_package, user: hidden_user, logged_by: current_user)
      end
      let(:additional_setup) { -> { Member.where(project:, user_id: hidden_user.id).destroy_all } }
      let(:params) do
        {
          hours: "PT10H",
          _links: {
            user: { href: api_v3_paths.user(hidden_user.id) }
          }
        }
      end

      it "updates the time entry" do
        expect(subject.status).to eq(200)
        expect(time_entry.reload.hours).to eq 10
      end
    end

    context "if sending an activity the project disables" do
      let(:disable_activity) do
        TimeEntryActivitiesProject.insert({ activity_id: activity.id, project_id: project.id, active: false })
      end

      let(:additional_setup) { -> { disable_activity } }

      it "returns 422 and complains about the activity" do
        expect(subject.status)
          .to be(422)

        expect(subject.body)
          .to be_json_eql("Activity is not set to one of the allowed values.".to_json)
          .at_path("message")
      end
    end

    context "when sending invalid params" do
      let(:params) do
        {
          _links: {
            entity: {
              href: api_v3_paths.work_package(work_package.id + 1)
            }
          }
        }
      end

      it "returns 422 and complains about entity being blank" do
        expect(subject.status)
          .to be(422)

        expect(subject.body)
          .to be_json_eql("Logged for can't be blank.".to_json)
          .at_path("message")
      end
    end
  end

  describe "DELETE api/v3/time_entries/:id" do
    let(:path) { api_v3_paths.time_entry(time_entry.id) }
    let(:permissions) { %i(edit_own_time_entries view_time_entries view_work_packages) }
    let(:params) {}

    before do
      time_entry
      other_time_entry
      custom_value

      delete path, params.to_json, "CONTENT_TYPE" => "application/json"
    end

    it "deleted the time entry" do
      expect(subject.status).to eq(204)
    end

    context "when lacking permissions" do
      let(:permissions) { %i(view_time_entries) }

      it "returns 403" do
        expect(subject.status)
          .to be(403)
      end
    end

    subject(:response) { last_response }

    shared_examples_for "deletes the time_entry" do
      it "responds with HTTP No Content" do
        expect(subject.status).to eq 204
      end

      it "removes the time_entry from the DB" do
        expect(TimeEntry).not_to exist(time_entry.id)
      end
    end

    shared_examples_for "does not delete the time_entry" do |status = 403|
      it "responds with #{status}" do
        expect(subject.status).to eq status
      end

      it "does not delete the time_entry" do
        expect(TimeEntry).to exist(time_entry.id)
      end
    end

    context "with the user being the author" do
      it_behaves_like "deletes the time_entry"
    end

    context "with the user not being the author" do
      let(:time_entry) { other_time_entry }

      context "but permission to edit all time entries" do
        let(:permissions) { %i(edit_time_entries view_time_entries view_work_packages) }

        it_behaves_like "deletes the time_entry"
      end

      context "with permission to delete own time entries" do
        it_behaves_like "does not delete the time_entry", 403
      end
    end
  end
end

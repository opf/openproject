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

RSpec.describe "User timeline feeds", type: :rails_request, with_ee: %i[resource_management] do
  shared_let(:project) { create(:project, enabled_module_names: %w[resource_management work_package_tracking]) }
  shared_let(:user) do
    create(:user, firstname: "Olivia", lastname: "Owner",
                  member_with_permissions: { project => %i[view_resource_planners view_work_packages] })
  end
  # Public so allocators other than the owner can reach it (edit-url scenarios).
  shared_let(:planner) { create(:resource_planner, project:, principal: user, public: true) }
  shared_let(:assignee) do
    create(:user, firstname: "Adam", lastname: "Assignee",
                  member_with_permissions: { project => %i[view_resource_planners view_work_packages] }).tap do |u|
      create(:user_working_hours, user: u, valid_from: Date.new(2026, 1, 1))
    end
  end
  shared_let(:wp) { create(:work_package, project:, subject: "Develop route optimization") }
  shared_let(:view) do
    ResourceUserTimeline.create!(name: "Timeline", parent: planner, project:, principal: user).tap do |v|
      v.update!(query: v.build_default_query.tap { |q| q.name = "Timeline" })
    end
  end

  before { login_as user }

  describe "resources" do
    it "returns the view's users as FullCalendar resources with rendered html" do
      get project_resource_planner_view_user_timeline_resources_path(project, planner, view, format: :json)

      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      ids = body["resources"].map { |r| r["id"].to_i }
      expect(ids).to include(user.id, assignee.id)
      cell = body["resources"].find { |r| r["id"].to_i == assignee.id }
      expect(cell.dig("extendedProps", "html")).to include("Adam Assignee")
    end

    it "tags each resource with its position so FullCalendar keeps the query order" do
      get project_resource_planner_view_user_timeline_resources_path(project, planner, view, format: :json)

      orders = response.parsed_body["resources"].pluck("order")
      expect(orders).to eq((0...orders.size).to_a)
    end

    it "flags an over-allocated user's row" do
      create(:resource_allocation, entity: wp, principal: assignee, requested_by: user,
                                   start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 5),
                                   allocated_time: 5 * 8 * 60)
      create(:resource_allocation, entity: wp, principal: assignee, requested_by: user,
                                   start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 5),
                                   allocated_time: 5 * 8 * 60)

      get project_resource_planner_view_user_timeline_resources_path(project, planner, view, format: :json)

      cell = response.parsed_body["resources"].find { |r| r["id"].to_i == assignee.id }
      expect(cell.dig("extendedProps", "html")).to include(I18n.t("resource_management.user_timeline.overbooked"))
    end

    it "flags a user with no work schedule, but not one who has one" do
      get project_resource_planner_view_user_timeline_resources_path(project, planner, view, format: :json)

      warning = I18n.t("resource_management.user_timeline.no_work_schedule")
      # `user` (Olivia) has no working hours; `assignee` (Adam) has the factory default.
      no_schedule = response.parsed_body["resources"].find { |r| r["id"].to_i == user.id }
      scheduled = response.parsed_body["resources"].find { |r| r["id"].to_i == assignee.id }

      expect(no_schedule.dig("extendedProps", "html")).to include(warning)
      expect(scheduled.dig("extendedProps", "html")).not_to include(warning)
    end

    it "shows the user's department (bold) and job title" do
      create(:department, lastname: "Product Team", members: [assignee])
      job_title = create(:user_custom_field, :string, name: "Position", semantic_key: :job_title)
      assignee.custom_values.create!(custom_field: job_title, value: "UX Designer")

      get project_resource_planner_view_user_timeline_resources_path(project, planner, view, format: :json)

      html = response.parsed_body["resources"].find { |r| r["id"].to_i == assignee.id }.dig("extendedProps", "html")
      expect(html).to include("<b>Product Team</b>")
      expect(html).to include("UX Designer")
    end

    it "joins the values of a multi-value job title field with a comma" do
      job_title = create(:user_custom_field, :multi_list, name: "Roles", semantic_key: :job_title,
                                                          possible_values: ["UX Designer", "Researcher"])
      job_title.possible_values.each do |option|
        assignee.custom_values.create!(custom_field: job_title, value: option)
      end

      get project_resource_planner_view_user_timeline_resources_path(project, planner, view, format: :json)

      html = response.parsed_body["resources"].find { |r| r["id"].to_i == assignee.id }.dig("extendedProps", "html")
      expect(html).to include("UX Designer, Researcher")
    end

    it "denies users without access" do
      login_as create(:user)
      get project_resource_planner_view_user_timeline_resources_path(project, planner, view, format: :json)

      expect(response).to have_http_status(:not_found).or have_http_status(:forbidden)
    end

    describe "utilization" do
      # Two working weeks, 80h for the assignee; FullCalendar sends local
      # timestamps with the end exclusive.
      let(:period) { { start: "2026-06-01T00:00:00+02:00", end: "2026-06-15T00:00:00+02:00" } }

      subject(:html_by_user_id) do
        get project_resource_planner_view_user_timeline_resources_path(project, planner, view, format: :json, **period)
        response.parsed_body["resources"].to_h { |resource| [resource["id"].to_i, resource.dig("extendedProps", "html")] }
      end

      before do
        create(:resource_allocation, entity: wp, principal: assignee, requested_by: user,
                                     start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 5),
                                     allocated_time: 24 * 60)
      end

      it "shows the time booked against the working time in the requested period" do
        expect(html_by_user_id[assignee.id]).to include("24h / 80h")
        expect(html_by_user_id[assignee.id]).to include("30%")
      end

      context "with a holiday in the period" do
        before { create(:non_working_day, date: Date.new(2026, 6, 10)) }

        it "reduces the working time" do
          expect(html_by_user_id[assignee.id]).to include("24h / 72h")
        end
      end

      context "when the user is absent for the whole period" do
        before do
          create(:user_non_working_time, user: assignee, start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 14))
        end

        it "shows a hint instead of the bar" do
          expect(html_by_user_id[assignee.id]).to include(I18n.t("resource_management.user_timeline.no_working_time"))
          expect(html_by_user_id[assignee.id]).not_to include("Progress-item")
        end
      end

      it "shows nothing for a user without a work schedule" do
        expect(html_by_user_id[user.id]).not_to include("Progress-item")
        expect(html_by_user_id[user.id]).not_to include(I18n.t("resource_management.user_timeline.no_working_time"))
      end

      context "without a requested period" do
        let(:period) { {} }

        it "shows no utilization" do
          expect(html_by_user_id[assignee.id]).not_to include("Progress-item")
        end
      end

      context "with more booked users" do
        let(:path) do
          project_resource_planner_view_user_timeline_resources_path(project, planner, view, format: :json, **period)
        end
        # The settings cache checks its freshness only now and then, so that query
        # comes and goes between otherwise identical requests.
        let(:query_count) do
          -> { ActiveRecord::QueryRecorder.new { get path }.log.grep_v(/FROM "settings"/).size }
        end

        it "takes the same number of queries" do
          get path
          baseline = query_count.call

          create_list(:user, 3, member_with_permissions: { project => %i[view_work_packages] }).each do |member|
            create(:user_working_hours, user: member, valid_from: Date.new(2026, 1, 1))
            create(:resource_allocation, entity: wp, principal: member, requested_by: user,
                                         start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 5),
                                         allocated_time: 60 * 60)
          end

          expect(query_count.call).to eq(baseline)
        end
      end
    end
  end

  describe "events" do
    shared_let(:allocation) do
      create(:resource_allocation, entity: wp, principal: assignee, requested_by: user,
                                   start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 5),
                                   allocated_time: 5 * 8 * 60)
    end

    def block_events
      response.parsed_body["events"]
    end

    def get_events
      get project_resource_planner_view_user_timeline_events_path(
        project, planner, view, start: "2026-05-25", end: "2026-07-01", format: :json
      )
    end

    it "places each allocation on its assigned user's row with the work package html" do
      get_events

      expect(response).to have_http_status(:ok)
      event = block_events.find { |e| e["id"] == allocation.id }
      expect(event["resourceId"]).to eq(assignee.id)
      expect(event).to include("start" => "2026-06-01", "end" => "2026-06-06")
      expect(event.dig("extendedProps", "html")).to include("Develop route optimization")
      # Carries its work package's status color on the bar's top edge.
      expect(event.dig("extendedProps", "html")).to include("op-rm-timeline-bar_status")
    end

    it "does not name the current project on its own allocations" do
      get_events

      html = block_events.find { |e| e["id"] == allocation.id }.dig("extendedProps", "html")
      expect(html).not_to include("op-rm-timeline-bar--project")
      expect(Nokogiri::HTML5.fragment(html).at_css("tool-tip").text).to eq("Develop route optimization")
    end

    context "with an allocation on a visible work package in another project" do
      let(:other_project) do
        create(:project, name: "Moonshot", enabled_module_names: %w[resource_management work_package_tracking])
      end
      let(:other_wp) { create(:work_package, project: other_project, subject: "Build the lander") }
      let!(:other_allocation) do
        create(:resource_allocation, entity: other_wp, principal: assignee, requested_by: assignee,
                                     start_date: Date.new(2026, 6, 15), end_date: Date.new(2026, 6, 19),
                                     allocated_time: 5 * 8 * 60)
      end
      let(:bar_event) do
        get_events
        block_events.find { |e| e["id"] == other_allocation.id }
      end
      let(:bar_html) { bar_event.dig("extendedProps", "html") }

      before do
        create(:member, principal: user, project: other_project,
                        roles: [create(:project_role, permissions: %i[view_resource_planners view_work_packages
                                                                      allocate_user_resources])])
      end

      it "offers no click action, even though the viewer may allocate in that project" do
        expect(bar_event.dig("extendedProps", "editUrl")).to be_nil
      end

      it "names the project on the bar" do
        project_label = Nokogiri::HTML5.fragment(bar_html).at_css(".op-rm-timeline-bar--project")

        expect(project_label.text).to eq("Moonshot")
      end

      it "carries the project and subject in the tooltip" do
        expect(Nokogiri::HTML5.fragment(bar_html).at_css("tool-tip").text).to eq("Moonshot - Build the lander")
      end
    end

    it "carries an edit url on each allocation event for a user who may allocate" do
      login_as create(:user, member_with_permissions: {
                        project => %i[view_resource_planners view_work_packages allocate_user_resources]
                      })
      get_events

      expect(block_events.map { |e| e.dig("extendedProps", "editUrl") })
        .to include(edit_project_resource_allocation_path(project, allocation))
    end

    it "omits the edit url for a user who may only view" do
      # the shared `user` has view permissions but not allocate_user_resources
      get_events

      expect(block_events).to all(satisfy { |e| e.dig("extendedProps", "editUrl").nil? })
    end

    it "paints a red background over the days a user works beyond their working hours" do
      create(:resource_allocation, entity: wp, principal: assignee, requested_by: user,
                                   start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 5),
                                   allocated_time: 5 * 8 * 60)
      get_events

      overbooked = block_events.select { |e| e["classNames"]&.include?("op-rm-timeline-overbooked") }
      expect(overbooked).to contain_exactly(
        include("resourceId" => assignee.id, "display" => "background", "start" => "2026-06-01", "end" => "2026-06-06")
      )
    end

    it "leaves a weekend between overbooked days unpainted" do
      create(:resource_allocation, entity: wp, principal: assignee, requested_by: user,
                                   start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 12),
                                   allocated_time: 50 * 60)
      get_events

      overbooked = block_events.select { |e| e["classNames"]&.include?("op-rm-timeline-overbooked") }
      expect(overbooked).to contain_exactly(
        include("start" => "2026-06-01", "end" => "2026-06-06"),
        include("start" => "2026-06-08", "end" => "2026-06-13")
      )
    end

    it "flags every allocation with time on an overbooked day and names those days",
       with_settings: { date_format: "%Y-%m-%d" } do
      create(:resource_allocation, entity: wp, principal: assignee, requested_by: user,
                                   start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 5),
                                   allocated_time: 5 * 8 * 60)
      get_events

      bar = block_events.find { |e| e["id"] == allocation.id }
      expect(bar.dig("extendedProps", "overbooked")).to be(true)
      expect(bar.dig("extendedProps", "html"))
        .to include(I18n.t("resource_management.user_timeline.overbooked_tooltip.dates", dates: "2026-06-01 - 2026-06-05"))
    end

    it "does not flag an allocation without time on an overbooked day" do
      later = create(:resource_allocation, entity: wp, principal: assignee, requested_by: user,
                                           start_date: Date.new(2026, 6, 15), end_date: Date.new(2026, 6, 19),
                                           allocated_time: 5 * 8 * 60)
      create(:resource_allocation, entity: wp, principal: assignee, requested_by: user,
                                   start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 5),
                                   allocated_time: 5 * 8 * 60)
      get_events

      expect(block_events.find { |e| e["id"] == later.id }.dig("extendedProps", "overbooked")).to be(false)
    end

    it "flags an allocation whose period contains no working day" do
      weekend = create(:resource_allocation, entity: wp, principal: assignee, requested_by: user,
                                             start_date: Date.new(2026, 6, 6), end_date: Date.new(2026, 6, 7),
                                             allocated_time: 60)
      get_events

      bar = block_events.find { |e| e["id"] == weekend.id }
      expect(bar.dig("extendedProps", "overbooked")).to be(true)
      expect(bar.dig("extendedProps", "html"))
        .to include(I18n.t("resource_management.user_timeline.overbooked_tooltip.unplannable"))
    end

    shared_examples "an undisclosed allocation bar" do
      it "renders the bar with its hours on the assignee's row" do
        expect(bar_html).to include(I18n.t("resource_management.allocation.hours", value: 40))
      end

      it "replaces the subject with the undisclosed label" do
        expect(bar_html).not_to include("Confidential rocket plans")
        expect(bar_html).to include(I18n.t("resource_management.timeline.undisclosed.work_package"))
      end

      it "replaces the tooltip with the undisclosed hint" do
        tooltip = Nokogiri::HTML5.fragment(bar_html).at_css("tool-tip")

        expect(tooltip.text).to eq(I18n.t("resource_management.timeline.undisclosed.tooltip"))
      end

      it "does not paint the work package's status color" do
        expect(bar_html).not_to include("--rm-status-color")
        expect(bar_html).not_to include("#AA0000")
      end

      it "offers no click action" do
        expect(bar_event.dig("extendedProps", "editUrl")).to be_nil
      end
    end

    context "with an allocation on a work package in another project" do
      let(:other_project) do
        create(:project, name: "Moonshot", enabled_module_names: %w[resource_management work_package_tracking])
      end
      let(:hidden_wp) do
        create(:work_package, project: other_project, subject: "Confidential rocket plans",
                              status: create(:status, color: create(:color, hexcode: "#AA0000")))
      end
      let!(:hidden_allocation) do
        create(:resource_allocation, entity: hidden_wp, principal: assignee, requested_by: assignee,
                                     start_date: Date.new(2026, 6, 15), end_date: Date.new(2026, 6, 19),
                                     allocated_time: 5 * 8 * 60)
      end
      let(:bar_event) do
        get_events
        block_events.find { |e| e["id"] == hidden_allocation.id }
      end
      let(:bar_html) { bar_event.dig("extendedProps", "html") }

      context "when the viewer cannot see that project" do
        it_behaves_like "an undisclosed allocation bar"

        it "does not name the project" do
          expect(bar_html).not_to include("Moonshot")
        end
      end

      context "when the viewer can see that project but not its work packages" do
        before do
          create(:member, principal: user, project: other_project,
                          roles: [create(:project_role, permissions: %i[view_resource_planners allocate_user_resources])])
        end

        it_behaves_like "an undisclosed allocation bar"

        it "names the project on the bar" do
          project_label = Nokogiri::HTML5.fragment(bar_html).at_css(".op-rm-timeline-bar--project")

          expect(project_label.text).to eq("Moonshot")
        end
      end
    end

    context "with more overbooked users" do
      # The settings cache checks its freshness only now and then, so that query
      # comes and goes between otherwise identical requests.
      let(:query_count) do
        -> { ActiveRecord::QueryRecorder.new { get_events }.log.grep_v(/FROM "settings"/).size }
      end

      # Overbooked from the start, so the first request already formats overbooked
      # dates and loads the viewer's date format.
      before do
        work_package = create(:work_package, project:, status: create(:status, color: create(:color)))
        create(:resource_allocation, entity: work_package, principal: assignee, requested_by: user,
                                     start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 1),
                                     allocated_time: 2 * 60)
      end

      it "takes the same number of queries" do
        get_events
        baseline = query_count.call

        create_list(:user, 3, member_with_permissions: { project => %i[view_work_packages] }).each do |member|
          create(:user_working_hours, user: member, valid_from: Date.new(2026, 1, 1))
          work_package = create(:work_package, project:, status: create(:status, color: create(:color)))
          create(:resource_allocation, entity: work_package, principal: member, requested_by: user,
                                       start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 1),
                                       allocated_time: 10 * 60)
        end

        expect(query_count.call).to eq(baseline)
      end
    end
  end

  describe "working-day background events" do
    # `assignee` already has the factory's Mon-Fri working week; weekends are
    # zero-capacity. `user` has no configured working hours.
    def background_events_for(user)
      get project_resource_planner_view_user_timeline_events_path(
        project, planner, view, start: "2026-06-22", end: "2026-06-29", format: :json
      )
      response.parsed_body["events"]
        .select { |e| e["display"] == "background" }
        .select { |e| e["resourceId"] == user.id }
    end

    it "paints a background run over the user's working days, broken by the weekend" do
      # 2026-06-22 (Mon) .. 2026-06-28 (Sun): one run Mon-Fri, Sat/Sun unpainted.
      events = background_events_for(assignee)

      expect(events).to contain_exactly(
        hash_including("start" => "2026-06-22", "end" => "2026-06-27", # exclusive end => through Fri 06-26
                       "display" => "background", "classNames" => ["op-rm-timeline-active"])
      )
    end

    it "paints nothing for a user without configured working hours" do
      expect(background_events_for(user)).to be_empty
    end
  end

  describe "non-working day events" do
    def non_working_events_for(user)
      get project_resource_planner_view_user_timeline_events_path(
        project, planner, view, start: "2026-06-22", end: "2026-07-13", format: :json
      )
      response.parsed_body["events"]
        .select { |e| (e["classNames"] || []).include?("op-rm-timeline-non-working") }
        .select { |e| e["resourceId"] == user.id }
    end

    it "emits a blue normal event for a user's time off, labeled with the working days lost" do
      create(:user_non_working_time, user: assignee,
                                     start_date: Date.new(2026, 6, 29), end_date: Date.new(2026, 7, 3))

      events = non_working_events_for(assignee)
      expect(events).to contain_exactly(hash_including("start" => "2026-06-29", "end" => "2026-07-04"))
      expect(events.first).not_to have_key("display") # a normal event, not a background span
      expect(events.first.dig("extendedProps", "html"))
        .to include(I18n.t("label_x_working_days_time_off", count: 5))
    end

    it "emits a global holiday on every user's row" do
      create(:non_working_day, date: Date.new(2026, 7, 1), name: "Republic Day")

      [user, assignee].each do |u|
        events = non_working_events_for(u)
        expect(events).to include(
          hash_including("start" => "2026-07-01", "end" => "2026-07-02")
        )
        expect(events.find { |e| e["start"] == "2026-07-01" }.dig("extendedProps", "html"))
          .to include("Republic Day")
      end
    end
  end
end

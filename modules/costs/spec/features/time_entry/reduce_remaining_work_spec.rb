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

RSpec.describe "Reducing remaining work when logging time", :js do
  shared_let(:activity) { create(:time_entry_activity, name: "Development") }

  shared_let(:ask_project) do
    create(:project_with_types,
           logged_time_reduces_remaining_work: "ask",
           time_entry_reduces_remaining_work_by_default: true)
  end
  shared_let(:always_project) do
    create(:project_with_types, logged_time_reduces_remaining_work: "always")
  end

  let!(:ask_work_package) do
    create(:work_package, subject: "Ask WP", project: ask_project, estimated_hours: 5.0, remaining_hours: 5.0)
  end
  let!(:always_work_package) do
    create(:work_package, subject: "Always WP", project: always_project, estimated_hours: 5.0, remaining_hours: 5.0)
  end

  let(:permissions) do
    %i[view_project view_work_packages view_own_time_entries log_own_time edit_own_time_entries]
  end
  let(:user) do
    create(:user, member_with_permissions: { ask_project => permissions, always_project => permissions })
  end

  let(:time_logging_modal) { Components::TimeLoggingModal.new }
  let(:checkbox) { "time_entry[reduce_remaining_work]" }

  before do
    login_as user
  end

  context "when logging time from my time without a preselected work package" do
    before do
      visit my_time_path(view_mode: "list")
      click_on I18n.t(:button_log_time)
      time_logging_modal.is_visible(true)
    end

    it "shows the checkbox only for work packages in projects that ask" do
      within("#time-entry-dialog") { expect(page).to have_no_field(checkbox) }

      time_logging_modal.update_field("entity_id", ask_work_package.subject)
      wait_for_network_idle
      within("#time-entry-dialog") { expect(page).to have_checked_field(checkbox) }

      time_logging_modal.update_field("entity_id", always_work_package.subject)
      wait_for_network_idle
      within("#time-entry-dialog") { expect(page).to have_no_field(checkbox) }

      time_logging_modal.update_field("entity_id", ask_work_package.subject)
      wait_for_network_idle
      within("#time-entry-dialog") { uncheck(checkbox) }

      time_logging_modal.update_field("hours_display", "2")
      time_logging_modal.update_field("activity_id", activity.name)
      time_logging_modal.submit
      time_logging_modal.is_visible(false)

      expect(ask_work_package.reload.remaining_hours).to eq(5.0)
    end
  end

  context "when logging time from the work package page" do
    before do
      visit work_package_path(ask_work_package)
      Pages::FullWorkPackage.new(ask_work_package, ask_project).select_from_context_menu("Log time")
      time_logging_modal.is_visible(true)
    end

    it "reduces the remaining work with the preselected checkbox" do
      within("#time-entry-dialog") { expect(page).to have_checked_field(checkbox) }

      time_logging_modal.update_field("hours_display", "2")
      time_logging_modal.update_field("activity_id", activity.name)
      time_logging_modal.submit
      time_logging_modal.is_visible(false)

      expect(ask_work_package.reload.remaining_hours).to eq(3.0)
    end
  end

  context "when editing a time entry that reduced remaining work" do
    let!(:time_entry) do
      create(:time_entry,
             entity: ask_work_package,
             project: ask_project,
             user:,
             activity:,
             hours: 2.0,
             remaining_work_reduction_in_minutes: 120)
    end

    before do
      ask_work_package.update_column(:remaining_hours, 3.0)

      visit cost_reports_path(ask_project.id,
                              { fields: ["WorkPackageId"],
                                operators: { WorkPackageId: "=" },
                                values: { WorkPackageId: [ask_work_package.id] },
                                set_filter: 1 })

      within("#result-table") { click_on accessible_name: "Edit" }
      time_logging_modal.is_visible(true)
    end

    it "gives the reduction back when the user unchecks the checkbox" do
      within("#time-entry-dialog") do
        expect(page).to have_checked_field(checkbox)
        uncheck(checkbox)
      end

      time_logging_modal.submit
      time_logging_modal.is_visible(false)

      expect(ask_work_package.reload.remaining_hours).to eq(5.0)
      expect(time_entry.reload.remaining_work_reduction_in_minutes).to be_nil
    end
  end
end

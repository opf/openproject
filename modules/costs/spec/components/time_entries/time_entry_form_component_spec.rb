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

require "rails_helper"

RSpec.describe TimeEntries::TimeEntryFormComponent, type: :component do
  let(:project) { build_stubbed(:project) }
  let(:work_package) { build_stubbed(:work_package, project:, subject: "Plan the conference") }
  let(:time_entry) { build(:time_entry, entity: work_package, project:, user: build_stubbed(:user)) }

  current_user { build_stubbed(:admin) }

  subject(:rendered_component) do
    render_inline(described_class.new(time_entry:, show_work_package: false, show_user: false))
  end

  context "when the dialog is fixed on a work package" do
    it "shows the work package in a disabled field" do
      expect(rendered_component).to have_field("Work package", with: "#{work_package.formatted_id} Plan the conference",
                                                               disabled: true)
    end

    it "still submits the work package" do
      expect(rendered_component).to have_field("time_entry[entity_id]", with: work_package.id.to_s, type: :hidden)
    end
  end

  context "when the work package has an error" do
    subject(:rendered_component) do
      render_inline(described_class.new(time_entry:, show_work_package: true, show_user: false))
    end

    before do
      time_entry.errors.add(:entity, :invalid)
    end

    it "shows the error on the work package field" do
      expect(rendered_component).to have_css(".FormControl-inlineValidation", text: "is invalid.")
    end
  end

  describe "time fields layout" do
    let(:time_fields_row) { page.find(".FormControl-horizontalGroup") }

    before { rendered_component }

    context "when start and end times can be tracked", with_settings: { allow_tracking_start_and_end_times: true } do
      it "shows start time, finish time and hours in one row below the date" do
        expect(time_fields_row).to have_field("time_entry[start_time]")
        expect(time_fields_row).to have_field("time_entry[end_time]")
        expect(time_fields_row).to have_field("time_entry[hours_display]")

        expect(time_fields_row).to have_no_css("opce-basic-single-date-picker")
        expect(rendered_component).to have_css("opce-basic-single-date-picker")
      end
    end

    context "when start and end times cannot be tracked", with_settings: { allow_tracking_start_and_end_times: false } do
      it "shows the date and hours in one row" do
        expect(time_fields_row).to have_css("opce-basic-single-date-picker")
        expect(time_fields_row).to have_field("time_entry[hours_display]")

        expect(rendered_component).to have_no_field("time_entry[start_time]")
        expect(rendered_component).to have_no_field("time_entry[end_time]")
      end
    end
  end

  describe "reducing remaining work" do
    let(:logged_time_reduces_remaining_work) { "ask" }
    let(:time_entry_reduces_remaining_work_by_default) { true }
    let(:project) do
      build_stubbed(:project, logged_time_reduces_remaining_work:, time_entry_reduces_remaining_work_by_default:)
    end
    let(:checkbox_label) { TimeEntry.human_attribute_name(:reduce_remaining_work) }

    it "preselects the project default for a new time entry" do
      expect(rendered_component).to have_checked_field(checkbox_label)
    end

    context "when time entries do not reduce remaining work by default" do
      let(:time_entry_reduces_remaining_work_by_default) { false }

      it "leaves the checkbox unchecked for a new time entry" do
        expect(rendered_component).to have_unchecked_field(checkbox_label)
      end
    end

    context "when editing a time entry that reduces remaining work" do
      let(:time_entry) do
        build_stubbed(:time_entry, entity: work_package, project:, remaining_work_reduction_in_minutes: 60)
      end
      let(:time_entry_reduces_remaining_work_by_default) { false }

      it "checks the checkbox" do
        expect(rendered_component).to have_checked_field(checkbox_label)
      end
    end

    context "when editing a time entry that does not reduce remaining work" do
      let(:time_entry) do
        build_stubbed(:time_entry, entity: work_package, project:, remaining_work_reduction_in_minutes: nil)
      end

      it "leaves the checkbox unchecked" do
        expect(rendered_component).to have_unchecked_field(checkbox_label)
      end
    end

    context "when the user explicitly chose not to reduce remaining work" do
      before { time_entry.reduce_remaining_work = false }

      it "keeps the choice" do
        expect(rendered_component).to have_unchecked_field(checkbox_label)
      end
    end

    context "when logged time always reduces remaining work" do
      let(:logged_time_reduces_remaining_work) { "always" }

      it "does not show the checkbox" do
        expect(rendered_component).to have_no_field(checkbox_label)
      end
    end

    context "in status-based progress mode", with_settings: { work_package_done_ratio: "status" } do
      it "does not show the checkbox" do
        expect(rendered_component).to have_no_field(checkbox_label)
      end
    end
  end

  context "when the time entry has no user", with_settings: { allow_tracking_start_and_end_times: true } do
    let(:time_entry) { build(:time_entry, :with_start_and_end_time, entity: work_package, project:, user: nil) }

    it "shows start and end time in the time zone of the time entry" do
      expect(rendered_component).to have_field("time_entry[start_time]", with: "06:30")
      expect(rendered_component).to have_field("time_entry[end_time]", with: "09:00")
    end
  end
end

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

RSpec.describe Statuses::RowComponent, type: :component do
  subject(:rendered_component) do
    with_request_url("/statuses") do
      render_inline(described_class.new(row: status, table:))
    end
  end

  let(:table) do
    Statuses::TableComponent.new(rows: Status.page(1).per_page(20), query:,
                                 workflow_counts: Status.workflow_counts(Status.all),
                                 default_workflow_counts: Status.default_workflow_counts(Status.all))
  end
  let(:query) { Queries::Statuses::StatusQuery.new(user: User.current) }
  let(:status) { create(:status, name: "In progress", default_done_ratio: 40) }
  let(:position) { 2 }

  # The menu offers a direction only while there is somewhere to go, so the row needs
  # a neighbor on either side.
  before do
    create(:status, name: "Above").update_column(:position, 1)
    status.update_column(:position, position)
    create(:status, name: "Below").update_column(:position, 3)
  end

  it "renders the status name as a link to its edit page" do
    expect(rendered_component).to have_link("In progress", href: "/statuses/#{status.id}/edit")
  end

  it "shows the color beside the name rather than in a column of its own" do
    status.update!(color: create(:color, name: "Blue", hexcode: "#1F83D6"))

    expect(rendered_component).to have_css(".op-border-box-grid__row-item--main-column .color--preview")
  end

  describe "the default status" do
    context "when the status is the default one" do
      let(:status) { create(:status, name: "New", is_default: true) }

      it "labels it beside the name" do
        expect(rendered_component).to have_test_selector("label-is-default", text: "Default")
      end

      it "explains the label on hover or keyboard focus" do
        text = "Preselected as the default status of new workflows. Work packages without a workflow start in this status."
        tooltip = rendered_component.css("tool-tip").find { it.text.strip == text }
        anchor = rendered_component.at_css("##{tooltip['for']}")

        expect(anchor["tabindex"]).to eq("0")
        expect(anchor.at_css("[data-test-selector='label-is-default']")).to be_present
      end
    end

    context "when the status is not the default one" do
      it "carries no label" do
        expect(rendered_component).to have_no_test_selector("label-is-default")
      end
    end
  end

  describe "flag columns" do
    context "when the status is closed" do
      let(:status) { create(:status, name: "Closed", category: "closed") }

      it "checks the closed column" do
        expect(rendered_component).to have_css("[data-test-selector='category']", text: "Closed")
      end
    end

    context "when the status is read-only", with_ee: %i[readonly_work_packages] do
      let(:status) { create(:status, name: "Rejected", is_readonly: true) }

      it "checks the read-only column" do
        expect(rendered_component).to have_css("[aria-label='Read-only']")
      end
    end

    context "when the status is read-only without an enterprise token", with_ee: false do
      let(:status) { create(:status, name: "Rejected", is_readonly: true) }

      it "leaves the read-only column unchecked, since the flag has no effect" do
        expect(rendered_component).to have_no_css("[aria-label='Read-only']")
      end
    end

    context "when the status carries no flag" do
      it "leaves every flag column unchecked", :aggregate_failures do
        expect(rendered_component).to have_no_css("[aria-label='Closed']")
        expect(rendered_component).to have_no_css("[aria-label='Read-only']")
      end
    end
  end

  describe "% Complete" do
    context "in status-based progress mode", with_settings: { work_package_done_ratio: "status" } do
      it "shows the default % Complete of the status" do
        expect(rendered_component).to have_test_selector("done-ratio", text: "40%")
      end
    end

    context "in work-based progress mode", with_settings: { work_package_done_ratio: "field" } do
      it "omits % Complete, which has no effect in that mode" do
        expect(rendered_component).to have_no_test_selector("done-ratio")
      end
    end
  end

  describe "reordering" do
    it "offers a drag handle and every move from the middle of the list", :aggregate_failures do
      expect(rendered_component).to have_css(".DragHandle[data-sortable-lists--item-target='handle']")
      expect(rendered_component).to have_button("Move to top")
      expect(rendered_component).to have_button("Move up")
      expect(rendered_component).to have_button("Move down")
      expect(rendered_component).to have_button("Move to bottom")
    end

    context "when the status is first" do
      let(:position) { 1 }

      it "offers the downward moves only", :aggregate_failures do
        expect(rendered_component).to have_no_button("Move to top")
        expect(rendered_component).to have_no_button("Move up")
        expect(rendered_component).to have_button("Move down")
        expect(rendered_component).to have_button("Move to bottom")
      end
    end

    context "when the status is last" do
      let(:position) { 3 }

      it "offers the upward moves only", :aggregate_failures do
        expect(rendered_component).to have_button("Move to top")
        expect(rendered_component).to have_button("Move up")
        expect(rendered_component).to have_no_button("Move down")
        expect(rendered_component).to have_no_button("Move to bottom")
      end
    end

    context "when reordering is not offered" do
      let(:query) do
        type = create(:type, name: "Task")
        Queries::Statuses::StatusQuery.new(user: User.current).tap { it.where("type", "=", [type.id.to_s]) }
      end

      it "drops the drag handle and every move, keeping edit and delete", :aggregate_failures do
        expect(rendered_component).to have_no_css(".DragHandle")
        expect(rendered_component).to have_no_button("Move to top")
        expect(rendered_component).to have_no_button("Move up")
        expect(rendered_component).to have_no_button("Move down")
        expect(rendered_component).to have_no_button("Move to bottom")
        expect(rendered_component).to have_link("Edit")
        expect(rendered_component).to have_button("Delete")
      end
    end
  end

  describe "workflows column" do
    context "when workflows use the status as their default" do
      before do
        create(:status_transition, new_status: status)
        create_list(:named_workflow, 2, default_status: status)
      end

      it "links the count of workflows using it to the workflows filtered by status" do
        expect(rendered_component)
          .to have_link("3 workflows", href: ApplicationController.helpers.status_workflows_filter_path(status))
      end

      def default_link
        rendered_component
        page.find_link(href: ApplicationController.helpers.status_default_workflows_filter_path(status))
      end

      it "links the count of workflows defaulting to it to the workflows filtered by default status" do
        link = default_link

        expect(link).to have_text("2")
        expect(link).to have_css("svg.octicon-home")
      end

      it "explains the default count on hover or keyboard focus" do
        link_id = default_link[:id]

        expect(page).to have_css("tool-tip[for='#{link_id}']", text: "Default status of 2 workflows")
      end
    end

    context "when no workflow defaults to the status" do
      before { create(:status_transition, new_status: status) }

      it "shows the count without the default marker" do
        expect(rendered_component).to have_link("1 workflow")
        expect(rendered_component).to have_no_css("svg.octicon-home")
      end
    end
  end
end

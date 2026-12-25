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

RSpec.describe ResourcePlannerViews::WorkPackageList::TableComponent, type: :component do
  include Rails.application.routes.url_helpers

  def columns_for(project)
    described_class.new(rows: [], view: nil, project:, resource_planner: nil).columns
  end

  it "names each work package's project on a global planner" do
    expect(columns_for(nil)).to eq(%i[subject project priority dates allocation allocated_members])
  end

  it "omits the column inside a project, where it would only repeat the page" do
    expect(columns_for(build_stubbed(:project))).to eq(%i[subject priority dates allocation allocated_members])
  end

  describe "sortable-lists wiring" do
    shared_let(:project) { create(:project, enabled_module_names: %w[resource_management work_package_tracking]) }
    shared_let(:user) do
      create(:user, member_with_permissions: { project => %i[view_resource_planners view_work_packages] })
    end
    shared_let(:resource_planner) { create(:resource_planner, project:, principal: user) }
    shared_let(:work_packages) { create_list(:work_package, 2, project:) }

    let(:view) do
      ResourceWorkPackageList.create!(name: "Hand-picked", parent: resource_planner, project:, principal: user, query:)
    end
    let(:list_type) { ResourceWorkPackageList::SORTABLE_LIST_TYPE }

    subject(:rendered) do
      render_inline(described_class.new(rows: work_packages, view:, project:, resource_planner:))
      page
    end

    before { login_as(user) }

    context "with a manually hand-picked view" do
      let(:query) do
        Query.new_default(project:, user:).tap do |q|
          q.name = "q"
          q.add_filter("manual_sort", "ow", [])
          q.sort_criteria = [%w[manual_sorting asc]]
          q.save!
        end
      end

      it "makes the table a sortable list moving through the reorder endpoint" do
        template = reorder_work_package_project_resource_planner_view_path(
          project, resource_planner, view, work_package_id: "__id__"
        ).sub("__id__", "{id}")

        expect(rendered).to have_css(
          "#resource-planner-work-package-list" \
          "[data-controller='sortable-lists sortable-lists--list']" \
          "[data-sortable-lists--list-type-value='#{list_type}']" \
          "[data-sortable-lists--list-drop-position-value='start']" \
          "[data-sortable-lists-move-url-template-value='#{template}']"
        )
      end

      it "makes each row a sortable item" do
        work_packages.each do |wp|
          expect(rendered).to have_sortable_item(wp, type: list_type, label: wp.subject, count: 1)
        end
      end
    end

    context "with an automatically filtered view" do
      let(:query) { Query.new_default(project:, user:).tap { |q| q.name = "q" }.tap(&:save!) }

      it "renders a plain table" do
        expect(rendered).to have_no_css("[data-controller~='sortable-lists']")
        expect(rendered).to have_no_sortable_item
      end
    end
  end
end

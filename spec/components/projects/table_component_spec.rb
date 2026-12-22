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

RSpec.describe Projects::TableComponent, type: :component do
  shared_let(:user) { create(:admin) }

  current_user { user }

  let(:query) { ProjectQuery.new(user:).select(:name).order(order) }

  let(:hierarchy_header) do
    with_controller_class(ProjectsController) do
      with_request_url("/projects") do
        vc_test_controller.action_name = "index"
        render_inline(described_class.new(query:, current_user: user))
      end
    end
    page.find("th[data-test-selector='project-table-hierarchy-header']")
  end

  describe "hierarchy header" do
    context "when the table is not sorted by hierarchy" do
      let(:order) { { name: :asc } }

      it "shows only the hierarchy icon, with the caption for screen readers" do
        expect(hierarchy_header["aria-label"]).to eq("Project hierarchy")
        expect(hierarchy_header).to have_css("a > .sr-only", exact_text: "Project hierarchy")
        expect(hierarchy_header).to have_octicon(:"op-hierarchy")
      end

      it "links to sorting by hierarchy" do
        link = hierarchy_header.find("a")

        expect(link[:href]).to eq("/projects?sortBy=#{CGI.escape(JSON.dump([%w[lft asc]]))}")
        expect(link[:title]).to eq('Sort by "Project hierarchy"')
      end

      it "does not mark the header as sorted" do
        expect(hierarchy_header["aria-sort"]).to be_nil
      end
    end

    context "when the table is sorted by hierarchy" do
      let(:order) { { lft: :asc } }

      it "marks the header as sorted ascending" do
        expect(hierarchy_header["aria-sort"]).to eq("ascending")
      end

      it "disables the link to sorting by hierarchy" do
        expect(hierarchy_header).to have_css("a[role='link'][aria-disabled='true']:not([href])")
      end
    end

    context "when the table is sorted by hierarchy descending" do
      let(:order) { { lft: :desc } }

      it "marks the header as sorted descending" do
        expect(hierarchy_header["aria-sort"]).to eq("descending")
      end
    end

    context "when the table is sorted by hierarchy with an invalid direction" do
      let(:order) { { lft: :up } }

      it "does not mark the header as sorted" do
        expect(hierarchy_header["aria-sort"]).to be_nil
      end

      it "links to sorting by hierarchy" do
        expect(hierarchy_header).to have_css("a[href]:not([aria-disabled])")
      end
    end
  end
end

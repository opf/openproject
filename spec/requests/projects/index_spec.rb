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

RSpec.describe "Project list", type: :rails_request, with_settings: { per_page_options: "1,20" } do
  shared_let(:projects) { create_list(:project, 3) }

  current_user { create(:admin) }

  it "shows the last page when the requested page is past it", :aggregate_failures do
    get projects_path, params: { page: 9, per_page: 1 }

    expect(response).to have_http_status(:ok)
    expect(page).to have_text("(3 - 3/3)")
  end

  describe "sorting by hierarchy", :aggregate_failures do
    let(:hierarchy_header) { page.find("th[data-test-selector='project-table-hierarchy-header']") }

    { "asc" => "ascending", "desc" => "descending" }.each do |direction, aria_sort|
      it "marks the hierarchy header as sorted #{aria_sort} and disables its link" do
        get projects_path, params: { sortBy: JSON.dump([["lft", direction]]) }

        expect(response).to have_http_status(:ok)
        expect(hierarchy_header["aria-sort"]).to eq(aria_sort)
        expect(hierarchy_header).to have_css("a[role='link'][aria-disabled='true']:not([href])")
      end
    end

    it "does not mark the hierarchy header as sorted for an invalid direction" do
      get projects_path, params: { sortBy: JSON.dump([%w[lft up]]) }

      expect(response).to have_http_status(:ok)
      expect(hierarchy_header["aria-sort"]).to be_nil
      expect(hierarchy_header).to have_css("a[href]:not([aria-disabled])")
    end
  end
end

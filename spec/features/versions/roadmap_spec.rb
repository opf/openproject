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

RSpec.describe "Roadmap", :js do
  include_context "with axe on Cuprite"

  shared_let(:type) { create(:type, is_in_roadmap: true) }
  shared_let(:project) { create(:project, types: [type]) }
  shared_let(:alpha) { create(:version, project:, name: "Alpha") }
  shared_let(:beta) { create(:version, project:, name: "Beta") }
  shared_let(:alpha_work_package) { create(:work_package, project:, type:, version: alpha) }
  shared_let(:beta_work_package) { create(:work_package, project:, type:, version: beta) }

  shared_let(:admin) { create(:admin) }

  current_user { admin }

  let(:roadmap_page) { Pages::Versions::Roadmap.new(project:) }

  it "is accessible" do
    roadmap_page.visit!

    expect(page).to have_region "Related work packages Alpha", count: 1
    expect(page).to have_region "Related work packages Beta", count: 1
    expect(page).to be_axe_clean.skipping("link-in-text-block")
  end
end

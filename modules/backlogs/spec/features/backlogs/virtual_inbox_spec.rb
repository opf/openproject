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
require_relative "../../support/pages/backlog"

RSpec.describe "Virtual backlog inbox", :js do
  create_shared_association_defaults_for_work_package_factory

  shared_let(:project) { create(:project, enabled_module_names: %w[work_package_tracking backlogs]) }
  shared_let(:first_page) { create_list(:work_package, OpPrimer::VirtualListComponent::PAGE_SIZE, project:, sprint: nil) }
  shared_let(:matching) { create(:work_package, project:, sprint: nil, subject: "Review prototype") }

  let(:backlogs_page) { Pages::Backlog.new(project) }

  current_user { create(:admin) }

  it "evicts offscreen cards, loads the last page and preserves filtering when switching back" do
    backlogs_page.visit!
    click_link "Try virtual inbox (read-only)"

    total = first_page.size + 1
    expect(page).to have_heading "Inbox · #{total} work packages"
    expect(page).to have_css(%[li[aria-posinset="1"][aria-setsize="#{total}"] article])
    click_button "Last"
    expect(page).to have_css(%[li[aria-posinset="#{total}"] article])
    expect(page).to have_no_css('li[aria-posinset="1"]', visible: :all)

    click_button "First"
    expect(page).to have_css('li[aria-posinset="1"] article')
    expect(page).to have_no_css(%[li[aria-posinset="#{total}"]], visible: :all)

    backlogs_page.apply_subject_filter("prototype")
    expect(page).to have_css('li[aria-setsize="1"]', text: matching.subject)
    click_link "Switch to interactive inbox"
    backlogs_page.expect_inbox_items(items: [matching])
    backlogs_page.expect_inbox_work_package_count(1)
  end
end

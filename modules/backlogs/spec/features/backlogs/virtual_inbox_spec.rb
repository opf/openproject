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

  it "keeps unmounted work packages selected and moves the whole batch in Inbox order" do
    destination = create(:sprint, project:, name: "Destination sprint")
    first = first_page.first
    backlogs_page.visit!
    click_link "Try virtual inbox"

    last_position = first_page.size + 1
    click_button "Last"
    backlogs_page.toggle_card(matching)
    expect(page).to have_css(%[li[data-batch-selected][aria-posinset="#{last_position}"]])
    click_button "First"
    expect(page).to have_no_css(%[li[aria-posinset="#{last_position}"]], visible: :all)
    expect(page).to have_css('[data-sortable-lists-target="selectionCount"]', text: "1 work package selected.")
    backlogs_page.toggle_card(first)
    expect(page).to have_css('[data-sortable-lists-target="selectionCount"]', text: "2 work packages selected.")
    click_button "Last"
    expect(page).to have_no_css('li[aria-posinset="1"]', visible: :all)
    expect(page).to have_css('li[data-batch-selected] article[aria-describedby~="op-backlogs-batch-selected-description"]',
                             text: matching.subject)

    backlogs_page.open_destination_dialog(matching, "Move to sprint")
    backlogs_page.expect_destination_dialog("Move to sprint", work_packages: [first, matching])
    backlogs_page.submit_destination_dialog("Move to sprint", option: destination.name)
    backlogs_page.expect_sprint_items_in_order(destination, items: [first, matching])
    backlogs_page.expect_no_selected_cards
  end

  it "keeps the focused card in view when a frame refresh changes its position" do
    destination = create(:sprint, project:)
    create_list(:work_package, OpPrimer::VirtualListComponent::PAGE_SIZE, project:, sprint: nil)
    backlogs_page.visit!
    click_link "Try virtual inbox"
    expect(page).to have_css('li[aria-posinset="1"] article')
    click_button "Middle"
    backlogs_page.focus_work_package_card(matching)

    first_page.last.update!(sprint: destination)
    wait_for_turbo_frame(frame: "backlogs_container") do
      page.execute_script("document.querySelector('#backlogs_container').reload()")
    end

    selector = %[turbo-virtual-list #work_package_#{matching.id}[aria-posinset="#{first_page.size}"] article:focus]
    expect(page).to have_css(selector)
    expect(find(selector).evaluate_script(<<~JS)).to be(true)
      this.getBoundingClientRect().top >= this.closest('turbo-virtual-list').getBoundingClientRect().top &&
        this.getBoundingClientRect().bottom <= this.closest('turbo-virtual-list').getBoundingClientRect().bottom
    JS
  end

  it "focuses the next card when a frame refresh removes the focused one" do
    next_card = create(:work_package, project:, sprint: nil)
    create_list(:work_package, OpPrimer::VirtualListComponent::PAGE_SIZE, project:, sprint: nil)
    backlogs_page.visit!
    click_link "Try virtual inbox"
    expect(page).to have_css('li[aria-posinset="1"] article')
    click_button "Middle"
    backlogs_page.focus_work_package_card(matching)

    matching.destroy!
    wait_for_turbo_frame(frame: "backlogs_container") do
      page.execute_script("document.querySelector('#backlogs_container').reload()")
    end

    expect(page).to have_no_css("#work_package_#{matching.id}")
    expect(page).to have_css("turbo-virtual-list #work_package_#{next_card.id} article:focus")
  end

  it "keeps its place when a card far down the list moves to a sprint" do
    destination = create(:sprint, project:, name: "Destination sprint")
    others = create_list(:work_package, OpPrimer::VirtualListComponent::PAGE_SIZE * 2, project:, sprint: nil)
    backlogs_page.visit!
    click_link "Try virtual inbox"
    expect(page).to have_css('li[aria-posinset="1"] article')
    click_button "Last"
    expect(page).to have_css("#work_package_#{others.last.id} article")

    backlogs_page.open_destination_dialog(others[-2], "Move to sprint")
    backlogs_page.submit_destination_dialog("Move to sprint", option: destination.name)
    backlogs_page.expect_sprint_items_in_order(destination, items: [others[-2]])

    expect(page).to have_css(%[#work_package_#{others.last.id}[aria-setsize="#{first_page.size + others.size}"] article])
  end

  it "blocks batch moves on an outdated list until a retry has brought the new order" do
    create(:sprint, project:)
    backlogs_page.visit!
    click_link "Try virtual inbox"
    expect(page).to have_css('li[aria-posinset="1"] article')
    first, second = first_page
    backlogs_page.toggle_card(first)
    backlogs_page.toggle_card(second)

    create(:work_package, project:, sprint: nil)
    ferrum_page = page.driver.browser.page
    failing = true
    ferrum_page.network.intercept
    ferrum_page.on(:request) do |request|
      if failing && request.url.include?("/backlogs/backlog?")
        request.respond(responseCode: 500, responseHeaders: { "Content-Type" => "text/html" }, body: "Broken")
      else
        request.continue
      end
    end

    click_button "Last"
    expect(page).to have_css('[role="alert"]', text: "Could not load cards.")
    click_button "First"
    backlogs_page.work_package_card(first).find(:button, accessible_name: "Work package actions").click
    expect(page).to have_no_css("action-menu :popover-open")

    failing = false
    click_button "Retry"
    expect(page).to have_css(%[li[aria-setsize="#{first_page.size + 2}"]])
    expect(page).to have_no_css('[role="alert"]', text: "Could not load cards.")
    expect(page).to have_text("2 work packages selected.")
    backlogs_page.open_destination_dialog(first, "Move to sprint")
    backlogs_page.expect_destination_dialog("Move to sprint", work_packages: [first, second])
  end

  it "extends a keyboard range past the mounted window and clears it with Escape" do
    backlogs_page.visit!
    click_link "Try virtual inbox"
    first = first_page.first
    expect(page).to have_css('li[aria-posinset="1"] article')
    backlogs_page.focus_work_package_card(first)
    backlogs_page.work_package_card(first).send_keys(:space)
    backlogs_page.work_package_card(first).send_keys(%i[shift end])

    expect(page).to have_css("li[data-batch-selected] article:focus", text: matching.subject)
    expect(page).to have_text("#{first_page.size + 1} work packages selected.")
    backlogs_page.work_package_card(matching).send_keys(:escape)
    backlogs_page.expect_no_selected_cards
    click_button "First"
    expect(page).to have_css('li[aria-posinset="1"] article')
    backlogs_page.expect_no_selected_cards
  end

  it "evicts offscreen cards, loads the last page and preserves filtering when switching back" do
    backlogs_page.visit!
    click_link "Try virtual inbox"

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
    click_link "Switch to standard inbox"
    backlogs_page.expect_inbox_items(items: [matching])
    backlogs_page.expect_inbox_work_package_count(1)
  end
end

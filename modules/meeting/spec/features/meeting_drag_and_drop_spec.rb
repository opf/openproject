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

require_relative "../support/pages/meetings/show"

# Selenium-driven: Pragmatic drag and drop needs real native drag events.
RSpec.describe "Meeting drag and drop", :js, :selenium do
  shared_let(:project) { create(:project, enabled_module_names: %w[meetings]) }
  shared_let(:user) do
    create(:user, member_with_permissions: { project => %i[view_meetings edit_meetings manage_agendas manage_outcomes] })
  end

  let(:meeting) { create(:meeting, project:, author: user) }
  let!(:section1) { create(:meeting_section, meeting:, title: "Section 1") }
  let!(:section2) { create(:meeting_section, meeting:, title: "Section 2") }
  let!(:first_item) { create(:meeting_agenda_item, meeting:, meeting_section: section1, title: "First item") }
  let!(:second_item) { create(:meeting_agenda_item, meeting:, meeting_section: section1, title: "Second item") }
  let!(:third_item) { create(:meeting_agenda_item, meeting:, meeting_section: section2, title: "Third item") }

  let(:show_page) { Pages::Meetings::Show.new(meeting) }

  before do
    login_as user
    show_page.visit!
  end

  def item_selector(item)
    "[data-sortable-lists--item-type-value='meeting_agenda_item'][data-sortable-lists--item-id-value='#{item.id}']"
  end

  def section_selector(section)
    "[data-sortable-lists--item-type-value='meeting_section'][data-sortable-lists--item-id-value='#{section.id}']"
  end

  def drag_handle(element)
    element.first("[data-sortable-lists--item-target~='handle']")
  end

  def drag_item(item, before: nil, after: nil, into: nil)
    target, edge =
      if before then [find(item_selector(before)), :top]
      elsif after then [find(item_selector(after)), :bottom]
      else
        [find("#meeting_section_#{into.id}-list", visible: :all).ancestor(".Box"), :bottom]
      end

    drag_via_handle(handle: drag_handle(find(item_selector(item))), target:, edge:)
  end

  def drag_section(section, before: nil, after: nil)
    target, edge = before ? [find(section_selector(before)), :top] : [find(section_selector(after)), :bottom]

    drag_via_handle(handle: drag_handle(find(section_selector(section))), target:, edge:)
  end

  def drag_via_handle(handle:, target:, edge:)
    rect = target.native.rect
    offset = [6, rect.height / 4].min
    offset_y = { top: offset - (rect.height / 2), bottom: (rect.height / 2) - offset }.fetch(edge, 0).round

    wait_for_turbo_stream { perform_native_drag(source: handle, target:, offset_x: 0, offset_y:) }

    expect(page).to have_no_css("[data-pdnd-honey-pot]", wait: 2, visible: :all)
  end

  def expect_items_in_order(section, *items)
    within("#meeting-sections-show-component-#{section.id}") do
      expect(page).to have_css(items.map { |item| "li.Box-row#{item_selector(item)}" }.join(" + "))
    end
  end

  def expect_sections_in_order(*sections)
    expect(page).to have_css(sections.map { |section| section_selector(section) }.join(" + "))
  end

  def expect_main_add_button(disabled:)
    within("#meeting-agenda-items-new-button-component") do
      expect(page).to have_button(I18n.t(:button_add), disabled:)
    end
  end

  def positions(*records)
    records.map { |record| record.reload.position }
  end

  it "reorders an item within its section, repeatedly, and persists the order" do
    drag_item(first_item, after: second_item)
    expect_items_in_order(section1, second_item, first_item)

    drag_item(first_item, before: second_item)
    expect_items_in_order(section1, first_item, second_item)

    drag_item(second_item, before: first_item)
    expect_items_in_order(section1, second_item, first_item)

    show_page.visit!
    expect_items_in_order(section1, second_item, first_item)
  end

  it "moves an item into another section and into an empty section" do
    empty_section = create(:meeting_section, meeting:, title: "Empty section")
    show_page.visit!

    drag_item(first_item, after: third_item)
    expect_items_in_order(section2, third_item, first_item)
    wait_for { first_item.reload.meeting_section }.to eq(section2)

    drag_item(second_item, into: empty_section)
    show_page.expect_agenda_item_in_section(title: "Second item", section: empty_section)
    wait_for { second_item.reload.meeting_section }.to eq(empty_section)
  end

  it "moves items between the agenda and the backlog" do
    drag_item(first_item, into: meeting.backlog)
    show_page.expect_agenda_item_in_section(title: "First item", section: meeting.backlog)
    wait_for { first_item.reload.meeting_section }.to eq(meeting.backlog)

    drag_item(first_item, before: third_item)
    expect_items_in_order(section2, first_item, third_item)
    wait_for { first_item.reload.meeting_section }.to eq(section2)
  end

  it "reorders sections, repeatedly, and persists the order" do
    section3 = create(:meeting_section, meeting:, title: "Section 3")
    show_page.visit!

    drag_section(section3, before: section1)
    expect_sections_in_order(section3, section1, section2)
    wait_for { positions(section1, section2, section3) }.to eq([2, 3, 1])

    drag_section(section1, after: section2)
    expect_sections_in_order(section3, section2, section1)

    show_page.visit!
    expect_sections_in_order(section3, section2, section1)
  end

  it "keeps open editors through section moves and lets dragging go on" do
    page.driver.browser.manage.window.resize_to(1920, 2400)
    section3 = create(:meeting_section, meeting:, title: "Section 3")
    create(:meeting_agenda_item, meeting:, meeting_section: section3, title: "Fourth item")
    show_page.visit!

    show_page.select_action(first_item, "Edit")
    show_page.expect_item_edit_form(first_item)
    show_page.open_add_item_relative(third_item, position: :below)
    expect(page).to have_css("#meeting-agenda-items-new-component-relative-#{third_item.id}-below form")
    show_page.select_section_action(section3, I18n.t(:label_section_rename))
    expect(page).to have_field("Title", with: "Section 3")

    drag_section(section3, before: section1)
    expect_sections_in_order(section3, section1, section2)

    show_page.expect_item_edit_form(first_item)
    expect(page).to have_css("#meeting-agenda-items-new-component-relative-#{third_item.id}-below form")
    expect(page).to have_field("Title", with: "Section 3")

    drag_section(section1, after: section2)
    expect_sections_in_order(section3, section2, section1)
    show_page.expect_item_edit_form(first_item)

    drag_item(third_item, after: second_item)
    expect_items_in_order(section1, first_item, second_item, third_item)
    show_page.expect_item_edit_form(first_item)
  end

  it "moves without asking while a form holds unsaved input, and keeps that input" do
    show_page.add_agenda_item_to_section(section: section2, save: false) do
      fill_in "Title", with: "Draft"
    end

    drag_item(second_item, before: first_item)
    expect_items_in_order(section1, second_item, first_item)
    wait_for { positions(second_item, first_item) }.to eq([1, 2])

    drag_section(section2, before: section1)
    expect_sections_in_order(section2, section1)
    wait_for { positions(section2, section1) }.to eq([1, 2])

    within("#meeting-sections-show-component-#{section2.id}") do
      expect(page).to have_field("Title", with: "Draft")
    end
  end

  it "takes the server's agenda after a refused drop and keeps dragging" do
    third_item.destroy!

    drag_item(first_item, after: third_item)

    expect(page).to have_text(I18n.t(:error_invalid_list_move_anchor))
    expect(page).to have_no_css(item_selector(third_item))
    expect_items_in_order(section1, first_item, second_item)
    expect(first_item.reload.meeting_section).to eq(section1)

    drag_item(first_item, after: second_item)
    expect_items_in_order(section1, second_item, first_item)
    wait_for { positions(second_item, first_item) }.to eq([1, 2])
  end

  it "keeps adding disabled under an open new item form when a drop is refused" do
    show_page.add_agenda_item(save: false) { nil }
    expect_main_add_button(disabled: true)

    third_item.destroy!
    drag_item(first_item, after: third_item)

    expect(page).to have_text(I18n.t(:error_invalid_list_move_anchor))
    expect(page).to have_css("#meeting-agenda-items-form-component-new")
    expect_main_add_button(disabled: true)
  end

  it "shows the meeting as closed when a drop is refused because it was closed elsewhere" do
    expect_main_add_button(disabled: false)

    meeting.update_column(:state, Meeting.states[:closed])
    drag_item(second_item, before: first_item)

    expect(page).to have_text(I18n.t(:text_agenda_item_not_editable_anymore))
    expect(page).to have_no_css(item_selector(first_item))
    expect_main_add_button(disabled: true)
    within("#meetings-side-panel-state-component") do
      expect(page).to have_link(I18n.t(:label_meeting_reopen_action))
      expect(page).to have_no_link(I18n.t(:label_meeting_in_progress_action))
    end
  end

  context "in a closed meeting" do
    let(:meeting) { create(:meeting, project:, author: user, state: :closed) }

    it "drags once the meeting is reopened" do
      show_page.reopen_meeting

      drag_item(second_item, before: first_item)
      expect_items_in_order(section1, second_item, first_item)
      wait_for { positions(second_item, first_item) }.to eq([1, 2])
    end
  end

  context "with the backlog collapsed" do
    it "keeps it collapsed through item and section moves" do
      show_page.click_on_backlog
      show_page.expect_backlog(collapsed: true)

      drag_item(first_item, after: third_item)
      expect_items_in_order(section2, third_item, first_item)
      show_page.expect_backlog(collapsed: true)

      drag_section(section2, before: section1)
      expect_sections_in_order(section2, section1)
      show_page.expect_backlog(collapsed: true)
    end
  end

  it "moves items and sections through their menus" do
    wait_for_turbo_stream { show_page.select_action(second_item, I18n.t(:label_sort_highest)) }
    expect_items_in_order(section1, second_item, first_item)

    wait_for_turbo_stream { show_page.select_section_action(section2, I18n.t(:label_sort_higher)) }
    expect_sections_in_order(section2, section1)

    show_page.visit!
    expect_items_in_order(section1, second_item, first_item)
    expect_sections_in_order(section2, section1)
  end
end

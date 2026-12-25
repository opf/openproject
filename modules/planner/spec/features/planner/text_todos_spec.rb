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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"
require "support/edit_fields/text_editor_field"

RSpec.describe "To-dos from selected text", :js, with_flag: { planner: true } do
  let!(:status) { create(:default_status) }
  let!(:closed_status) { create(:closed_status) }
  let!(:priority) { create(:default_priority) }
  let(:team_project) { create(:project) }
  let(:user) do
    create(:user, member_with_permissions: {
             team_project => %i[view_work_packages edit_work_packages add_work_package_comments
                                edit_own_work_package_comments]
           })
  end
  let!(:work_package) do
    create(:work_package, project: team_project, subject: "Launch plan",
                          description: "We need a plan.\n\nThe **launch date** is missing, ask around.")
  end
  let(:description) { ".inline-edit--container.description .read-value--html" }

  current_user { user }

  def select_text(container, text)
    expect(page).to have_css(container, text:, wait: 20)

    page.execute_script(<<~JS, page.find(container), text)
      const [container, text] = arguments;
      const walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT);
      const nodes = [];
      while (walker.nextNode()) nodes.push(walker.currentNode);
      const whole = nodes.map((node) => node.data).join('');
      const start = whole.indexOf(text);
      const range = document.createRange();
      let passed = 0;
      nodes.forEach((node) => {
        const end = passed + node.length;
        if (start >= passed && start < end) range.setStart(node, start - passed);
        if (start + text.length > passed && start + text.length <= end) range.setEnd(node, start + text.length - passed);
        passed = end;
      });
      window.getSelection().removeAllRanges();
      window.getSelection().addRange(range);
    JS
  end

  def create_todo(message)
    page.find_test_selector("planner-create-text-todo").click
    within_test_selector("planner-text-todo-composer") do
      fill_in "Add a to-do", with: message
      page.find_test_selector("planner-text-todo-save").click
    end
    expect(page).to have_no_test_selector("planner-text-todo-composer")
  end

  def highlighted_texts
    page.evaluate_script("Array.from(CSS.highlights.get('planner-text-todo') || []).map((range) => range.toString())")
  end

  it "creates a to-do from the description and opens it where the text is", :aggregate_failures do
    visit project_work_package_path(team_project, work_package, "activity")
    select_text(description, "launch date is missing")
    create_todo("Ask Maya")

    marker = page.find("#{description} .planner-text-todo-marker")
    expect(marker["aria-label"]).to eq("To-do: Ask Maya")
    expect(marker).to have_css("img.op-avatar")
    expect(highlighted_texts).to eq(["launch date is missing"])

    marker.hover
    within_test_selector("planner-text-todo-preview") do
      expect(page).to have_text("Ask Maya", count: 1)
    end

    marker.click
    expect(page).to have_no_test_selector("planner-text-todo-preview")
    expect(page).to have_css("#{description} .planner-text-todo-marker[data-open]")
    within_test_selector("planner-text-todo-panel") do
      expect(page).to have_css(".op-uc-container", text: "Ask Maya")
      fill_in "Write a message", with: "She is away until Monday"
      page.find_test_selector("planner-text-todo-send").click
      expect(page).to have_css(".op-uc-container", text: "She is away until Monday")

      page.find_test_selector("planner-text-todo-toggle").click
    end
    expect(page).to have_no_test_selector("planner-text-todo-panel")
    expect(page).to have_no_css(".planner-text-todo-marker")
    expect(highlighted_texts).to be_empty

    click_on "Undo"
    expect(page).to have_css("#{description} .planner-text-todo-marker")
    expect(page).to have_no_text("To-do closed")
    expect(highlighted_texts).to eq(["launch date is missing"])
    expect(page).to have_no_css(".inline-edit--container.description.-active")
    expect(work_package.reload.description).to eq("We need a plan.\n\nThe **launch date** is missing, ask around.")
  end

  it "finds the text again in a comment, coming from My planner", :aggregate_failures do
    journal = work_package.journals.last
    journal.update_column(:notes, "Please check the budget before Friday.")
    visit project_work_package_path(team_project, work_package, "activity")
    comment = "[data-anchor-comment-id='#{journal.id}'] .op-uc-container"
    select_text(comment, "the budget")
    create_todo("Ask finance")
    expect(page).to have_css("#{comment} .planner-text-todo-marker")

    journal.update_column(:notes, "Hello everyone! Please check the budget before Friday.")
    visit planner_path
    click_on "“the budget”"

    expect(page).to have_test_selector("planner-text-todo-panel", text: "Ask finance", wait: 20)
    expect(highlighted_texts).to eq(["the budget"])

    within_test_selector("planner-text-todo-panel") do
      page.first("action-menu button").click
      accept_confirm { page.find_test_selector("planner-text-todo-delete").click }
    end
    expect(page).to have_no_test_selector("planner-text-todo-panel")
    expect(page).to have_no_css(".planner-text-todo-marker")
  end

  describe "while editing the description" do
    let(:field) { TextEditorField.new(page, "description") }
    let(:editable) { ".inline-edit--container.description .ck-editor__editable_inline" }

    def type_at_start(text)
      page.find(editable).click
      page.find(editable).send_keys(%i[control home], text)
    end

    def edit_description
      visit project_work_package_path(team_project, work_package, "activity")
      expect(page).to have_css(description, text: "launch date", wait: 20)
      yield if block_given?
      field.activate!
    end

    it "keeps to-dos at their text, and saves where it went" do
      edit_description do
        select_text(description, "launch date is missing")
        create_todo("Ask Maya")
        expect(page).to have_css("#{description} .planner-text-todo-marker")
      end
      expect(page).to have_css("#{editable} .planner-text-todo-marker")
      type_at_start("Hello! ")
      expect(highlighted_texts).to eq(["launch date is missing"])

      page.find("#{editable} .planner-text-todo-marker").click
      within_test_selector("planner-text-todo-panel") { expect(page).to have_text("Ask Maya") }
      page.send_keys(:escape)

      select_text(editable, "date")
      page.find(editable).send_keys("day")
      expect(page).to have_css(editable, text: "launch day is missing")
      field.save!

      expect(page).to have_css("#{description} .planner-text-todo-marker", wait: 20)
      expect(highlighted_texts).to eq(["launch day is missing"])
      wait_for { Planner::TextAnchor.last.quote }.to eq("launch day is missing")
      expect(work_package.reload.description).to include("Hello! We need a plan.").and include("launch day")
      expect(work_package.description).not_to include("planner")
    end

    it "creates a to-do on saved text at once, and one on new text together with it", :aggregate_failures do
      edit_description
      select_text(editable, "ask around")
      create_todo("Who knows more?")
      expect(page).to have_css("#{editable} .planner-text-todo-marker")
      expect(Planner::TextAnchor.pluck(:quote)).to eq(["ask around"])

      type_at_start("Book the venue. ")
      select_text(editable, "the venue")
      create_todo("Compare prices")
      expect(page).to have_css("#{editable} .planner-text-todo-draft")
      expect(Planner::TextAnchor.count).to eq(1)

      dismiss_confirm { field.cancel_by_click }
      expect(page).to have_css("#{editable} .planner-text-todo-draft")

      field.save!
      expect(page).to have_css("#{description} .planner-text-todo-marker", count: 2, wait: 20)
      expect(Planner::TextAnchor.order(:id).pluck(:quote)).to eq(["ask around", "the venue"])
      expect(work_package.reload.description).to start_with("Book the venue. We need a plan.")
    end

    it "discards a to-do on new text when editing is cancelled", :aggregate_failures do
      edit_description
      type_at_start("Book the venue. ")
      select_text(editable, "the venue")
      create_todo("Compare prices")

      accept_confirm { field.cancel_by_click }
      expect(page).to have_css(description, text: "launch date")
      expect(page).to have_no_css(".planner-text-todo-draft")
      expect(Planner::TextAnchor.count).to eq(0)
    end
  end

  it "keeps to-dos at their text while a comment is edited" do
    journal = work_package.journals.last
    journal.update_columns(notes: "Please check the budget before Friday.", user_id: user.id)
    visit project_work_package_path(team_project, work_package, "activity")
    comment = "[data-anchor-comment-id='#{journal.id}']"
    select_text("#{comment} .op-uc-container", "the budget before")
    create_todo("Ask finance")
    expect(page).to have_css("#{comment} .planner-text-todo-marker")

    page.find_test_selector("op-wp-journal-#{journal.id}-action-menu").click
    page.find_test_selector("op-wp-journal-#{journal.id}-edit").click
    editable = "#{comment} .ck-editor__editable_inline"
    expect(page).to have_css("#{editable} .planner-text-todo-marker", wait: 20)
    page.find(editable).click
    page.find(editable).send_keys(%i[control home], "Hello! ")
    select_text(editable, "budget")
    page.find(editable).send_keys("costs")
    page.within(comment) { page.find_test_selector("op-submit-work-package-journal-form").click }

    expect(page).to have_css("#{comment} .op-uc-container:not(.ck-content) .planner-text-todo-marker", wait: 20)
    expect(highlighted_texts).to eq(["the costs before"])
    wait_for { Planner::TextAnchor.last.quote }.to eq("the costs before")
    expect(journal.reload.notes).to eq("Hello! Please check the costs before Friday.")
  end

  describe "sharing it by mentioning somebody", with_ee: %i[work_package_sharing] do
    let!(:commenter_role) { create(:comment_work_package_role) }
    let!(:colleague) do
      create(:user, firstname: "Rosanna", lastname: "Test",
                    member_with_permissions: { team_project => %i[view_work_packages] })
    end

    def pick_emoji
      page.find_test_selector("planner-message-smiley").click
      expect(page).to have_css("em-emoji-picker")
      wait_for do
        page.evaluate_script(<<~JS)
          (() => {
            const emoji = document.querySelector("em-emoji-picker").shadowRoot.querySelector("button[aria-label='👍']");
            emoji?.click();
            return !!emoji;
          })()
        JS
      end.to be(true)
    end

    def write_message_with_mention_emoji_and_image
      field = page.find_field("Add a to-do")
      field.send_keys("When is it")
      page.find_test_selector("planner-message-mention").click
      expect(page).to have_css("[role=option]", text: "Rosanna Test")
      field.send_keys("ros", :enter)
      wait_for { field.value }.to eq("When is it @Rosanna Test ")
      pick_emoji
      wait_for { field.value }.to eq("When is it @Rosanna Test 👍")
      page.find_field(type: "file", visible: :all).attach_file(Rails.root.join("spec/fixtures/files/image.png"))
      expect(page).to have_css(".planner-message-field--image img", wait: 20)
    end

    it "lets them take part, with emojis and images" do
      visit project_work_package_path(team_project, work_package, "activity")
      select_text(description, "launch date is missing")
      page.find_test_selector("planner-create-text-todo").click
      within_test_selector("planner-text-todo-composer") do
        expect(page).to have_no_test_selector("planner-message-smiley")
        write_message_with_mention_emoji_and_image
        page.find_test_selector("planner-text-todo-save").click
      end

      page.find("#{description} .planner-text-todo-marker").click
      within_test_selector("planner-text-todo-panel") do
        expect(page).to have_text("Shared with Rosanna Test")
        expect(page).to have_css(".op-uc-container .user-mention", text: "Rosanna Test")
        expect(page).to have_css(".op-uc-container img")
      end

      perform_enqueued_jobs
      todo = Planner::TaskLink.last.task
      expect(todo.subject).to eq("When is it Rosanna Test 👍")
      notification = Notification.find_by!(recipient: colleague, resource: todo)
      expect(notification.reason).to eq("mentioned")

      login_as colleague
      visit notifications_center_path
      expect(page).to have_text("Shared by #{user.name}", wait: 20)
      expect(page).to have_no_text("My space")
      Pages::Notifications::Center.new.click_item(notification)
      expect(page).to have_test_selector("planner-text-todo-panel", text: "Shared by #{user.name}", wait: 20)
      within_test_selector("planner-text-todo-panel") do
        expect(page).to have_no_test_selector("planner-text-todo-toggle")
        fill_in "Write a message", with: "On Monday"
        page.find_test_selector("planner-text-todo-send").click
        expect(page).to have_css(".op-uc-container", text: "On Monday")
      end
      expect(page).to have_no_current_path(/planner_todo/)
    end
  end
end

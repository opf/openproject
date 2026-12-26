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

RSpec.describe "Threads about selected text", :js, with_flag: { planner: true } do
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

  # Capybara can't look for fields in a shadow root.
  def message_field(label)
    page.find(".planner-message-field--editor").shadow_root.find("[contenteditable='true'][aria-label='#{label}']", wait: 20)
  end

  def start_thread(message, *options)
    page.find_test_selector("planner-create-discussion").click
    within_test_selector("planner-discussion-composer") do
      message_field("Start a thread").send_keys(message)
      options.each { page.find_test_selector(it).click }
      page.find_test_selector("planner-discussion-save").click
    end
    expect(page).to have_no_test_selector("planner-discussion-composer")
  end

  def highlighted_texts
    page.evaluate_script("Array.from(CSS.highlights.get('planner-discussion') || []).map((range) => range.toString())")
  end

  it "creates a to-do from a message, which leads back to it" do
    visit project_work_package_path(team_project, work_package, "activity")
    select_text(description, "launch date is missing")
    start_thread("Rosanna books the room on Monday")
    page.find("#{description} .planner-discussion-marker").click

    message = ".planner-discussion-panel [data-planner-message-id]"
    select_text(message, "the room")
    expect(page).to have_no_test_selector("planner-create-discussion")
    page.find_test_selector("planner-create-todo").click
    page.find("[data-test-selector='planner-text-todo-composer'] input[type=text]").send_keys("Ask for the key", :enter)
    expect(page).to have_css("#{message} .planner-discussion-marker")
    expect(page).to have_no_test_selector("planner-text-todo-composer")

    page.find("#{message} .planner-discussion-marker").click
    expect(page).to have_test_selector("planner-discussion-panel", text: "Ask for the key")

    visit planner_path
    page.find_test_selector("planner-context", text: "Thread message: [...] the room [...]").click
    expect(page).to have_css("#{message} .planner-discussion-marker", wait: 20)
    expect(highlighted_texts).to include("the room")
  end

  it "creates a to-do from the description and opens it where the text is", :aggregate_failures do
    visit project_work_package_path(team_project, work_package, "activity")
    select_text(description, "launch date is missing")
    start_thread("Ask Maya")

    marker = page.find("#{description} .planner-discussion-marker")
    expect(marker["aria-label"]).to eq("Thread: Ask Maya")
    expect(marker).to have_css("img.op-avatar")
    expect(highlighted_texts).to eq(["launch date is missing"])

    marker.hover
    within_test_selector("planner-discussion-preview") do
      expect(page).to have_text("Ask Maya", count: 1)
    end

    marker.click
    expect(page).to have_no_test_selector("planner-discussion-preview")
    expect(page).to have_css("#{description} .planner-discussion-marker[data-open]")
    within_test_selector("planner-discussion-panel") do
      expect(page).to have_css(".op-uc-container", text: "Ask Maya")
      message_field("Reply").send_keys("She is away until Monday")
      page.find_test_selector("planner-discussion-send").click
      expect(page).to have_css(".op-uc-container", text: "She is away until Monday")

      page.find_test_selector("planner-discussion-toggle").click
    end
    expect(page).to have_no_test_selector("planner-discussion-panel")
    expect(page).to have_no_css(".planner-discussion-marker")
    expect(highlighted_texts).to be_empty

    click_on "Undo"
    expect(page).to have_css("#{description} .planner-discussion-marker")
    expect(page).to have_no_text("Thread resolved")
    expect(highlighted_texts).to eq(["launch date is missing"])
    expect(page).to have_no_css(".inline-edit--container.description.-active")
    expect(work_package.reload.description).to eq("We need a plan.\n\nThe **launch date** is missing, ask around.")
  end

  it "finds the text again in a comment, coming from a link", :aggregate_failures do
    journal = work_package.journals.last
    journal.update_column(:notes, "Please check the budget before Friday.")
    visit project_work_package_path(team_project, work_package, "activity")
    comment = "[data-anchor-comment-id='#{journal.id}'] .op-uc-container"
    select_text(comment, "the budget")
    start_thread("Ask finance", "planner-discussion-restrict")
    expect(page).to have_css("#{comment} .planner-discussion-marker .planner-discussion-lock")

    journal.update_column(:notes, "Hello everyone! Please check the budget before Friday.")
    discussion = Planner::Discussion.sole
    visit project_work_package_path(team_project, work_package, "activity", planner_discussion: discussion.id)

    expect(page).to have_test_selector("planner-discussion-panel", text: "Ask finance", wait: 20)
    expect(highlighted_texts).to eq(["the budget"])

    within_test_selector("planner-discussion-panel") do
      page.first("action-menu button").click
      accept_confirm { page.find_test_selector("planner-discussion-delete").click }
    end
    expect(page).to have_no_test_selector("planner-discussion-panel")
    expect(page).to have_no_css(".planner-discussion-marker")
  end

  describe "creating a to-do instead" do
    let(:panel) { "[data-test-selector='planner-discussion-panel']" }

    def create_todo(subject)
      page.find_test_selector("planner-create-todo").click
      page.find_field("New to-do").send_keys(subject, :enter)
    end

    it "keeps it at the text until it is done", :aggregate_failures do
      visit project_work_package_path(team_project, work_package, "todos")
      select_text(description, "launch date")
      create_todo("Ask Maya")

      marker = "#{description} button[aria-label='To-do: Ask Maya']"
      expect(page).to have_css(marker)
      expect(page).to have_test_selector("planner-work-package-todos", text: "Ask Maya")
      expect(Planner::Discussion.count).to eq(0)

      page.find(marker).click
      expect(page).to have_css(panel, text: "Only you can see this.")
      expect(page).to have_no_css(".planner-message-field--editor", visible: :visible)
      page.find_test_selector("planner-text-todo-edit").click
      within("#planner-edit-todo-dialog") do
        fill_in "To-do", with: "Ask Rosanna"
        page.find_test_selector("planner-edit-todo-submit").click
      end
      expect(page).to have_no_css("#planner-edit-todo-dialog")

      page.find("#{description} button[aria-label='To-do: Ask Rosanna']").click
      page.find_test_selector("planner-text-todo-toggle").click
      expect(page).to have_no_css("#{description} .planner-discussion-marker")
      click_on "Undo"
      expect(page).to have_css("#{description} button[aria-label='To-do: Ask Rosanna']")
    end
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
      wait_for_network_idle
      yield if block_given?
      field.activate!
    end

    it "keeps to-dos at their text, and saves where it went" do
      edit_description do
        select_text(description, "launch date is missing")
        start_thread("Ask Maya")
        expect(page).to have_css("#{description} .planner-discussion-marker")
      end
      expect(page).to have_css("#{editable} .planner-discussion-marker")
      type_at_start("Hello! ")
      expect(highlighted_texts).to eq(["launch date is missing"])

      page.find("#{editable} .planner-discussion-marker").click
      within_test_selector("planner-discussion-panel") { expect(page).to have_text("Ask Maya") }
      page.send_keys(:escape)

      select_text(editable, "date")
      page.find(editable).send_keys("day")
      expect(page).to have_css(editable, text: "launch day is missing")
      field.save!

      expect(page).to have_css("#{description} .planner-discussion-marker", wait: 20)
      expect(highlighted_texts).to eq(["launch day is missing"])
      wait_for { Planner::TextAnchor.last.quote }.to eq("launch day is missing")
      expect(work_package.reload.description).to include("Hello! We need a plan.").and include("launch day")
      expect(work_package.description).not_to include("planner")
    end

    it "creates a to-do on saved text at once, and one on new text together with it", :aggregate_failures do
      edit_description
      select_text(editable, "ask around")
      start_thread("Who knows more?")
      expect(page).to have_css("#{editable} .planner-discussion-marker")
      expect(Planner::TextAnchor.pluck(:quote)).to eq(["ask around"])

      type_at_start("Book the venue. ")
      select_text(editable, "the venue")
      start_thread("Compare prices")
      expect(page).to have_css("#{editable} .planner-discussion-draft")
      expect(Planner::TextAnchor.count).to eq(1)

      dismiss_confirm { field.cancel_by_click }
      expect(page).to have_css("#{editable} .planner-discussion-draft")

      field.save!
      expect(page).to have_css("#{description} .planner-discussion-marker", count: 2, wait: 20)
      expect(Planner::TextAnchor.order(:id).pluck(:quote)).to eq(["ask around", "the venue"])
      expect(work_package.reload.description).to start_with("Book the venue. We need a plan.")
    end

    it "discards a to-do on new text when editing is cancelled", :aggregate_failures do
      edit_description
      type_at_start("Book the venue. ")
      select_text(editable, "the venue")
      start_thread("Compare prices")

      accept_confirm { field.cancel_by_click }
      expect(page).to have_css(description, text: "launch date")
      expect(page).to have_no_css(".planner-discussion-draft")
      expect(Planner::TextAnchor.count).to eq(0)
    end
  end

  it "keeps to-dos at their text while a comment is edited" do
    journal = work_package.journals.last
    journal.update_columns(notes: "Please check the budget before Friday.", user_id: user.id)
    visit project_work_package_path(team_project, work_package, "activity")
    comment = "[data-anchor-comment-id='#{journal.id}']"
    select_text("#{comment} .op-uc-container", "the budget before")
    start_thread("Ask finance")
    expect(page).to have_css("#{comment} .planner-discussion-marker")

    page.find_test_selector("op-wp-journal-#{journal.id}-action-menu").click
    page.find_test_selector("op-wp-journal-#{journal.id}-edit").click
    editable = "#{comment} .ck-editor__editable_inline"
    expect(page).to have_css("#{editable} .planner-discussion-marker", wait: 20)
    page.find(editable).click
    page.find(editable).send_keys(%i[control home], "Hello! ")
    select_text(editable, "budget")
    page.find(editable).send_keys("costs")
    page.within(comment) { page.find_test_selector("op-submit-work-package-journal-form").click }

    expect(page).to have_css("#{comment} .op-uc-container:not(.ck-content) .planner-discussion-marker", wait: 20)
    expect(highlighted_texts).to eq(["the costs before"])
    wait_for { Planner::TextAnchor.last.quote }.to eq("the costs before")
    expect(journal.reload.notes).to eq("Hello! Please check the costs before Friday.")
  end

  it "formats messages and links work packages in them", :aggregate_failures do
    linked = create(:work_package, project: team_project, subject: "Book the venue")
    visit project_work_package_path(team_project, work_package, "activity")
    select_text(description, "launch date is missing")
    page.find_test_selector("planner-create-discussion").click

    within_test_selector("planner-discussion-composer") do
      expect(page).to have_no_test_selector("planner-message-smiley")
      field = message_field("Start a thread")
      field.send_keys("Blocked by ##venue")
      page.find(".planner-message-field--editor").shadow_root.find("[role='option']", text: "Book the venue", wait: 20).click
      field.send_keys(:enter, "- first", :enter, "second <b>", %i[control enter])
    end

    expect(page).to have_no_test_selector("planner-discussion-composer")
    message = Planner::Message.last
    expect(message.text).to match(/\ABlocked by ###{linked.id}\s+[*-]\s+first\s+[*-]\s+second &lt;b>\z/)
    expect(message.discussion.title).to start_with("Blocked by ##{linked.id}")

    page.find("#{description} .planner-discussion-marker").click
    within_test_selector("planner-discussion-panel") do
      expect(page).to have_css("opce-macro-wp-quickinfo", text: "Book the venue", wait: 20)
      expect(page).to have_css("li", text: "second <b>")
    end
  end

  describe "with the dialogs of the editor", :aggregate_failures do
    before do
      team_project.members.first.roles.first.add_permission!(:add_work_packages)
      visit project_work_package_path(team_project, work_package, "activity")
      select_text(description, "launch date is missing")
      page.find_test_selector("planner-create-discussion").click
    end

    def pick_from_slash_menu(query, title)
      field = message_field("Start a thread")
      # Work packages can only be created once the editor knows that they may be.
      wait_for_network_idle
      field.send_keys(query)
      page.find(".planner-message-field--editor").shadow_root.find("[role='option']", text: title, wait: 20).click
    end

    it "shows attributes of work packages" do
      pick_from_slash_menu("/attribute", "Work package attribute")
      dialog = page.find("[role='dialog'][aria-label='Insert work package attribute']", wait: 20)
      dialog.click
      expect(page).to have_test_selector("planner-discussion-composer")

      page.send_keys(:escape)
      expect(page).to have_no_css("[role='dialog'][aria-label='Insert work package attribute']")
      expect(page).to have_test_selector("planner-discussion-composer")

      page.send_keys(:escape)
      expect(page).to have_no_test_selector("planner-discussion-composer")
    end

    it "creates work packages" do
      pick_from_slash_menu("/create", "Create new work package")
      within("[data-testid='create-wp-modal']", wait: 20) do
        fill_in "Subject", with: "Ask the venue"
        click_on "Create"
      end
      expect(page).to have_no_css("[data-testid='create-wp-modal']", wait: 20)
      created = WorkPackage.find_by!(subject: "Ask the venue")

      message_field("Start a thread").send_keys(%i[control enter])
      expect(page).to have_no_test_selector("planner-discussion-composer")
      expect(Planner::Message.last.text).to match(/##+#{created.id}/)
    end
  end

  describe "mentioning somebody", with_ee: %i[work_package_sharing] do
    let!(:colleague) do
      create(:user, firstname: "Rosanna", lastname: "Test",
                    member_with_permissions: { team_project => %i[view_work_packages add_work_package_comments] })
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

    def menu_item(text)
      page.find(".planner-message-field--editor").shadow_root.find("[role='option']", text:, wait: 20)
    end

    def write_message_with_mention_emoji_and_image
      field = message_field("Start a thread")
      field.send_keys("When is it")
      page.find_test_selector("planner-message-mention").click
      menu_item("Rosanna Test")
      field.send_keys("ros")
      menu_item("Rosanna Test").click
      wait_for { field.text }.to include("When is it @Rosanna Test")
      pick_emoji
      wait_for { field.text }.to include("👍")
      page.find_field(type: "file", visible: :all).attach_file(Rails.root.join("spec/fixtures/files/image.png"))
      image = field.find("img", wait: 20)
      # The tools move down once it is shown.
      wait_for { page.evaluate_script("arguments[0].complete && arguments[0].clientHeight > 0", image) }.to be(true)
    end

    it "lets them take part, with emojis and images" do
      visit project_work_package_path(team_project, work_package, "activity")
      select_text(description, "launch date is missing")
      page.find_test_selector("planner-create-discussion").click
      within_test_selector("planner-discussion-composer") do
        expect(page).to have_no_test_selector("planner-message-smiley")
        write_message_with_mention_emoji_and_image
        page.find_test_selector("planner-discussion-restrict").click
        message_field("Start a thread").execute_script("this.focus()")
        page.send_keys("please", %i[control enter])
      end

      page.find("#{description} .planner-discussion-marker").click
      within_test_selector("planner-discussion-panel") do
        expect(page).to have_text("Shared with Rosanna Test")
        expect(page).to have_css(".op-uc-container .user-mention", text: "Rosanna Test")
        expect(page).to have_css(".op-uc-container img")
      end

      perform_enqueued_jobs
      discussion = Planner::Discussion.last
      expect(discussion).to be_restricted
      expect(discussion.messages.sole.text).to match(/👍\s+!\[image.png\]\(.+\)\s+please\z/)
      notification = Notification.find_by!(recipient: colleague, resource: work_package)

      login_as colleague
      visit notifications_center_path
      expect(page).to have_test_selector("op-ian-thread", text: "When is it", wait: 20)
      expect(page).to have_test_selector("op-ian-context", text: "Description: [...] launch date is missing [...]")
      Pages::Notifications::Center.new.click_item(notification)
      expect(page).to have_test_selector("planner-discussion-panel", text: "Shared by #{user.name}", wait: 20)
      within_test_selector("planner-discussion-panel") do
        expect(page).to have_no_test_selector("planner-discussion-toggle")
        message_field("Reply").send_keys("On Monday")
        page.find_test_selector("planner-discussion-send").click
        expect(page).to have_css(".op-uc-container", text: "On Monday")
      end
      expect(page).to have_no_current_path(/planner_discussion/)
    end
  end
end

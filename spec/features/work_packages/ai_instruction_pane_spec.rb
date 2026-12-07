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

RSpec.describe "Editor Assistant instructions",
               :js,
               with_flag: { ai_text_actions: true } do
  shared_let(:type) { create(:type) }
  shared_let(:project) { create(:project, types: [type]) }
  shared_let(:work_package) { create(:work_package, project:, type:, description: "Login page dont work.") }
  shared_let(:fix_grammar) { create(:ai_text_action, label: "Fix grammar") }
  shared_let(:user) { create(:admin) }

  let(:work_package_page) { Pages::FullWorkPackage.new(work_package, project) }
  let(:description) { TextEditorField.new(work_package_page, "description") }
  let(:pane) { page.find_test_selector("ai-text-transform-result") }
  let(:deltas) { ["Login page ", "does **not** work."] }

  before do
    allow(AI::TextTransforms::Gateway).to receive(:build)
      .and_return(AI::TextTransforms::FakeGateway.new(deltas:, answer: "Grammar fix"))

    login_as(user)
    work_package_page.visit!
    work_package_page.ensure_page_loaded
    description.activate!
    wait_for_network_idle
  end

  def write_instruction
    assistant = description.field_container.find(".op-ai-actions")
    assistant.find(".ck-splitbutton__arrow").click
    assistant.find(".ck-list__item", text: I18n.t("js.editor.ai_actions.write_instruction")).click

    expect(page).to have_test_selector("ai-text-transform-result")
    expect(pane).to have_text(I18n.t("ai.text_transform.pane.instruction_title"))
  end

  def instruction_field
    page.find_test_selector("ai-text-transform-instruction-field")
  end

  def finish_run
    AI::TextTransformJob.perform_now(AI::TextTransformRun.order(:id).last.id)
  end

  it "runs an instruction typed into the pane on the description and replaces it" do
    write_instruction
    expect(pane).to have_button("Run", disabled: true)

    instruction_field.fill_in(with: "Fix the grammar.")
    expect(page).to have_css("[data-test-selector='ai-text-transform-instruction-field']:focus")
    instruction_field.send_keys(%i[control enter])

    expect(pane).to have_text("Generating…")
    expect(pane).to have_test_selector("ai-text-transform-instruction", text: "Fix the grammar.")
    expect(AI::TextTransformRun.sole).to have_attributes(action: nil, instruction: "Fix the grammar.",
                                                         input: "Login page dont work.")

    finish_run
    expect(pane).to have_css("strong", text: "not")
    pane.click_button "Replace"
    expect(page).not_to have_test_selector("ai-text-transform-result")

    description.ckeditor.expect_value("Login page does not work.")
  end

  it "edits the instruction and runs it again on the original text" do
    write_instruction
    instruction_field.fill_in(with: "Fix the grammar.")
    pane.click_button "Run"
    expect(pane).to have_text("Generating…")
    finish_run
    expect(pane).to have_css("strong", text: "not")

    page.find_test_selector("ai-text-transform-edit-instruction").click
    expect(pane).to have_text(I18n.t("ai.text_transform.pane.previous_result"))
    expect(pane).to have_no_button("Replace")
    instruction_field.fill_in(with: "Make it friendly.")

    pane.click_button "Cancel"
    expect(pane).to have_button("Replace")
    expect(pane).to have_test_selector("ai-text-transform-instruction", text: "Fix the grammar.")

    page.find_test_selector("ai-text-transform-edit-instruction").click
    instruction_field.fill_in(with: "Make it friendly.")
    pane.click_button "Run"

    expect(pane).to have_test_selector("ai-text-transform-instruction", text: "Make it friendly.")
    rerun = AI::TextTransformRun.order(:id).last
    expect(rerun).to have_attributes(instruction: "Make it friendly.", input: "Login page dont work.")

    finish_run
    expect(pane).to have_button("Replace")
  end

  it "saves the instruction as a personal action that the Assistant offers right away" do
    write_instruction
    instruction_field.fill_in(with: "Fix the grammar.")
    pane.click_button "Run"
    expect(pane).to have_text("Generating…")
    finish_run
    expect(pane).to have_css("strong", text: "not")

    page.find_test_selector("ai-text-transform-save-instruction").click

    saved = page.find_test_selector("ai-text-transform-saved-action")
    expect(saved).to have_text("Saved as Grammar fix")
    action = AI::TextAction.personal_for(user).sole
    expect(saved).to have_link("Change", href: %r{/my/text_actions/#{action.id}/edit})

    pane.click_button "Discard"
    expect(page).not_to have_test_selector("ai-text-transform-result")

    assistant = description.field_container.find(".op-ai-actions")
    assistant.find(".ck-splitbutton__arrow").click
    expect(assistant.all(".ck-list__item").map(&:text))
      .to eq([I18n.t("js.editor.ai_actions.write_instruction"), "Grammar fix", "Fix grammar",
              I18n.t("js.editor.ai_actions.manage")])
  end

  it "keeps the instruction when the run is cancelled" do
    write_instruction
    instruction_field.fill_in(with: "Fix the grammar.")
    pane.click_button "Run"
    expect(pane).to have_text("Generating…")

    pane.click_button "Cancel"

    expect(instruction_field.value).to eq("Fix the grammar.")
    expect(AI::TextTransformRun.sole.cancel_requested).to be(true)
    expect(page).to have_test_selector("ai-text-transform-result")
  end

  it "closes the pane without running anything" do
    write_instruction

    pane.click_button "Cancel"

    expect(page).not_to have_test_selector("ai-text-transform-result")
    expect(AI::TextTransformRun.count).to eq(0)
  end

  context "when user-defined actions are disallowed", with_settings: { ai_text_actions_user_defined: false } do
    it "does not offer to write an instruction" do
      assistant = description.field_container.find(".op-ai-actions")
      assistant.find(".ck-splitbutton__arrow").click

      expect(assistant).to have_css(".ck-list__item", text: "Fix grammar")
      expect(assistant).to have_no_css(".ck-list__item", text: I18n.t("js.editor.ai_actions.write_instruction"))
    end
  end
end

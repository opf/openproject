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

RSpec.describe AI::TextTransforms::ResultPaneComponent::Instruction, type: :component do
  let(:scope) { "selection" }
  let(:request_id) { SecureRandom.uuid }
  let(:context) { AI::TextTransforms::Context.none }
  let(:run_form) { "form##{AI::TextTransforms::ResultPaneHelpers::RUN_FORM_ID}[action='/ai/text_transform_panes']" }

  subject do
    render_inline(described_class.new(pane:))
    page
  end

  context "when composing" do
    let(:pane) do
      AI::TextTransforms::ResultPaneState.composing(scope:, request_id:, context:, input: "Login page dont work.")
    end

    it "renders an empty instruction field in a form that carries the input" do
      form = subject.find(run_form)

      expect(form).to have_field("instruction", with: "", type: :textarea)
      expect(form).to have_field("input", type: :hidden, with: "Login page dont work.")
      expect(form).to have_field("request_id", type: :hidden, with: request_id)
      expect(form).to have_field("scope", type: :hidden, with: scope)
      expect(form).to have_no_field("rerun_of", type: :hidden)
    end

    it "wires the field to the pane controller" do
      field = subject.find("textarea[name='instruction']")

      expect(field["data-ai-text-transform-pane-target"]).to eq("instructionField")
      expect(field["data-action"]).to include("input->ai-text-transform-pane#instructionChanged",
                                              "keydown.ctrl+enter->ai-text-transform-pane#runInstruction",
                                              "keydown.meta+enter->ai-text-transform-pane#runInstruction")
    end
  end

  context "when composing again after a stopped run" do
    let(:source_run) { build_stubbed(:ai_text_transform_run, :instructed, :cancelled) }
    let(:pane) do
      AI::TextTransforms::ResultPaneState.composing(scope:, request_id:, context:, instruction: source_run.instruction,
                                                    source_run:)
    end

    it "keeps the instruction and reruns the stopped run's input" do
      form = subject.find(run_form)

      expect(form).to have_field("instruction", with: source_run.instruction)
      expect(form).to have_field("rerun_of", type: :hidden, with: source_run.uuid)
      expect(form).to have_no_field("input", type: :hidden)
    end
  end

  context "with a run that is done" do
    let(:run) { build_stubbed(:ai_text_transform_run, :instructed, :succeeded) }
    let(:pane) { AI::TextTransforms::ResultPaneState.new(run:, scope:, request_id:, context:) }

    it "shows the instruction with an Edit button and a hidden form to run it again" do
      expect(subject).to have_test_selector("ai-text-transform-instruction", text: run.instruction)
      expect(subject).to have_test_selector("ai-text-transform-edit-instruction")

      editing = subject.find("[data-ai-text-transform-pane-target='editingOnly']", visible: :hidden)
      expect(editing).to have_field("instruction", with: run.instruction, visible: :hidden)
      expect(editing).to have_field("rerun_of", type: :hidden, with: run.uuid)
    end
  end

  context "with a run that is done and not saved yet" do
    let(:run) { build_stubbed(:ai_text_transform_run, :instructed, :succeeded) }
    let(:pane) { AI::TextTransforms::ResultPaneState.new(run:, scope:, request_id:, context:) }
    let(:save_form_id) { AI::TextTransforms::ResultPaneHelpers::SAVE_FORM_ID }

    it "offers to save the instruction as an action" do
      expect(subject).to have_css("form##{save_form_id}[action='/ai/text_transform_panes/#{run.uuid}/save_action']")
      expect(subject).to have_css("button[form='#{save_form_id}']", text: I18n.t("ai.text_transform.pane.save_as_action"))
    end

    context "when user-defined actions are disallowed", with_settings: { ai_text_actions_user_defined: false } do
      it "does not offer to save it" do
        expect(subject).to have_no_test_selector("ai-text-transform-save-instruction")
      end
    end
  end

  context "with a run whose instruction was saved" do
    let(:saved_action) { build_stubbed(:ai_text_action, :personal, label: "Friendly <bug> reply") }
    let(:run) { build_stubbed(:ai_text_transform_run, :instructed, :succeeded, saved_action:) }
    let(:pane) { AI::TextTransforms::ResultPaneState.new(run:, scope:, request_id:, context:) }

    it "names the saved action and links to its settings in a new tab" do
      saved = subject.find("[data-test-selector='ai-text-transform-saved-action']")

      expect(saved).to have_css("strong", text: "Friendly <bug> reply")
      expect(saved).to have_link(I18n.t("ai.text_transform.pane.change"),
                                 href: "/my/text_actions/#{saved_action.id}/edit")
      expect(saved.find_link(I18n.t("ai.text_transform.pane.change"))[:target]).to eq("_blank")
      expect(subject).to have_no_test_selector("ai-text-transform-save-instruction")
    end
  end

  context "with a run that is generating" do
    let(:run) { build_stubbed(:ai_text_transform_run, :instructed, :running) }
    let(:pane) { AI::TextTransforms::ResultPaneState.new(run:, scope:, request_id:, context:) }

    it "shows the instruction read-only" do
      expect(subject).to have_test_selector("ai-text-transform-instruction", text: run.instruction)
      expect(subject).to have_no_test_selector("ai-text-transform-edit-instruction")
      expect(subject).to have_no_field("instruction", visible: :all)
    end
  end

  context "with a run of an action" do
    let(:run) { build_stubbed(:ai_text_transform_run, :succeeded) }
    let(:pane) { AI::TextTransforms::ResultPaneState.new(run:, scope:, request_id:, context:) }

    it "renders nothing" do
      expect(subject).to have_no_css(".op-ai-result-pane--instruction")
    end
  end
end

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

RSpec.describe AI::TextTransforms::Availability,
               with_flag: { ai_text_actions: true } do
  shared_let(:type) { create(:type) }
  shared_let(:other_type) { create(:type) }
  shared_let(:project) { create(:project, types: [type, other_type]) }
  shared_let(:work_package) { create(:work_package, project:, type:) }
  shared_let(:user) { create(:user) }
  shared_let(:other_user) { create(:user) }

  let(:gateway) { AI::TextTransforms::FakeGateway.new }
  let(:availability) { described_class.new(user:, gateway:) }
  let(:context) { AI::TextTransforms::Context.for_work_package(work_package) }
  let(:comments) { AI::TextTransforms::Context.for_work_package(work_package, area: :work_package_comments) }
  let(:no_context) { AI::TextTransforms::Context.none }
  let(:action) { create(:ai_text_action) }

  describe "#assistant" do
    it "is available when flag and gateway agree" do
      expect(availability.assistant).to be_available
      expect(availability.assistant.reason).to be_nil
    end

    it "reports the feature flag", with_flag: { ai_text_actions: false } do
      expect(availability.assistant.reason).to eq(:feature_disabled)
    end

    it "reports the gateway" do
      availability = described_class.new(user:, gateway: AI::TextTransforms::FakeGateway.new(ready: false))

      expect(availability.assistant.reason).to eq(:llm_unavailable)
    end

    it "asks the gateway only once" do
      allow(gateway).to receive(:readiness).and_call_original

      2.times { availability.assistant }

      expect(gateway).to have_received(:readiness).once
    end
  end

  describe "#action" do
    it "accepts an active everywhere action without any context" do
      expect(availability.action(action, no_context)).to be_available
    end

    it "accepts an active everywhere action with a work package context" do
      expect(availability.action(action, context)).to be_available
    end

    it "rejects an inactive action" do
      action.update!(active: false)

      expect(availability.action(action, context).reason).to eq(:action_inactive)
    end

    it "requires a context for actions scoped to all work package types" do
      action.update!(usage_scope: "all_work_package_types")

      expect(availability.action(action, no_context).reason).to eq(:context_required)
      expect(availability.action(action, context)).to be_available
    end

    it "offers actions of work package types only in the description" do
      action.update!(usage_scope: "all_work_package_types")

      expect(availability.action(action, comments).reason).to eq(:area_mismatch)
    end

    it "offers actions for work package comments only in comments" do
      action.update!(usage_scope: "work_package_comments")

      expect(availability.action(action, comments)).to be_available
      expect(availability.action(action, context).reason).to eq(:area_mismatch)
      expect(availability.action(action, no_context).reason).to eq(:area_mismatch)
    end

    it "requires a context for actions scoped to specific types" do
      action = create(:ai_text_action, :for_specific_types, types: [type])

      expect(availability.action(action, no_context).reason).to eq(:context_required)
    end

    it "matches specific types against the context type" do
      action = create(:ai_text_action, :for_specific_types, types: [other_type])

      expect(availability.action(action, context).reason).to eq(:type_mismatch)

      action.update!(types: [type])
      expect(availability.action(action, context)).to be_available
    end

    it "requires a template when the action injects it" do
      action.update!(usage_scope: "all_work_package_types", injects_type_template: true)

      expect(availability.action(action, context).reason).to eq(:template_missing)

      type.default_variant.update!(default_work_package_description: "## Steps")
      fresh_context = AI::TextTransforms::Context.for_work_package(work_package.reload)
      expect(availability.action(action, fresh_context)).to be_available
    end

    it "reports a missing context before a missing template" do
      action.update!(usage_scope: "all_work_package_types", injects_type_template: true)

      expect(availability.action(action, no_context).reason).to eq(:context_required)
    end

    it "reports a type mismatch before a missing template" do
      action = create(:ai_text_action, :for_specific_types, injects_type_template: true, types: [other_type])

      expect(availability.action(action, context).reason).to eq(:type_mismatch)
    end

    it "reports the assistant before the action" do
      availability = described_class.new(user:, gateway: AI::TextTransforms::FakeGateway.new(ready: false))
      action.update!(active: false)

      expect(availability.action(action, context).reason).to eq(:llm_unavailable)
    end

    it "accepts the user's own personal action" do
      own_action = create(:ai_text_action, user:)

      expect(availability.action(own_action, context)).to be_available
    end

    it "rejects another user's personal action" do
      foreign_action = create(:ai_text_action, user: other_user)

      expect(availability.action(foreign_action, context).reason).to eq(:not_owner)
    end

    it "rejects personal actions while user-defined actions are disallowed",
       with_settings: { ai_text_actions_user_defined: false } do
      own_action = create(:ai_text_action, user:)

      expect(availability.action(own_action, context).reason).to eq(:user_defined_disabled)
      expect(availability.action(action, context)).to be_available
    end
  end

  describe "#instructions" do
    it "allows instructions" do
      expect(availability.instructions).to be_available
    end

    it "rejects instructions while user-defined actions are disallowed",
       with_settings: { ai_text_actions_user_defined: false } do
      expect(availability.instructions.reason).to eq(:user_defined_disabled)
    end

    it "reports the assistant first", with_flag: { ai_text_actions: false } do
      expect(availability.instructions.reason).to eq(:feature_disabled)
    end
  end

  describe "#runnable" do
    it "accepts a type-scoped action without any context" do
      action.update!(usage_scope: "specific_work_package_types", types: [other_type])

      expect(availability.runnable(action)).to be_available
    end

    it "rejects an inactive action" do
      action.update!(active: false)

      expect(availability.runnable(action).reason).to eq(:action_inactive)
    end

    it "reports the assistant first", with_flag: { ai_text_actions: false } do
      expect(availability.runnable(action).reason).to eq(:feature_disabled)
    end

    it "rejects another user's personal action" do
      foreign_action = create(:ai_text_action, user: other_user)

      expect(availability.runnable(foreign_action).reason).to eq(:not_owner)
    end

    it "rejects a personal action once user-defined actions are disallowed",
       with_settings: { ai_text_actions_user_defined: false } do
      own_action = create(:ai_text_action, user:)

      expect(availability.runnable(own_action).reason).to eq(:user_defined_disabled)
    end
  end

  describe "#actions_for" do
    it "returns matching active actions ordered by position" do
      second = create(:ai_text_action, position: 2)
      first = create(:ai_text_action, position: 1)
      create(:ai_text_action, active: false)
      create(:ai_text_action, :for_specific_types, types: [other_type])

      expect(availability.actions_for(context)).to eq([first, second])
    end

    it "lists only the actions for the editor of the context" do
      everywhere = create(:ai_text_action)
      in_descriptions = create(:ai_text_action, :in_descriptions)
      in_comments = create(:ai_text_action, :in_comments)

      expect(availability.actions_for(no_context)).to eq([everywhere])
      expect(availability.actions_for(context)).to eq([everywhere, in_descriptions])
      expect(availability.actions_for(comments)).to eq([everywhere, in_comments])
    end

    it "is empty when the assistant is unavailable", with_flag: { ai_text_actions: false } do
      create(:ai_text_action)

      expect(availability.actions_for(context)).to eq([])
    end

    it "lists the user's personal actions first and omits those of other users" do
      instance_action = create(:ai_text_action)
      second_own_action = create(:ai_text_action, user:)
      create(:ai_text_action, user: other_user)
      first_own_action = create(:ai_text_action, user:)
      first_own_action.move_to_top

      expect(availability.actions_for(context)).to eq([first_own_action, second_own_action, instance_action])
    end

    it "omits personal actions while user-defined actions are disallowed",
       with_settings: { ai_text_actions_user_defined: false } do
      instance_action = create(:ai_text_action)
      create(:ai_text_action, user:)

      expect(availability.actions_for(context)).to eq([instance_action])
    end
  end

  describe "REASONS" do
    it "lists every reason the service can answer" do
      expect(described_class::REASONS)
        .to contain_exactly(:feature_disabled, :llm_unavailable, :action_inactive, :user_defined_disabled,
                            :not_owner, :area_mismatch, :context_required, :type_mismatch, :template_missing)
    end
  end
end

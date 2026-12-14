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

RSpec.describe Automation do
  let(:stubbed_instance) { build_stubbed(:automation, :with_button_trigger) }
  let(:in_memory_instance) { build(:automation, :with_button_trigger) }
  let(:instance) { create(:automation, :with_button_trigger, name: "zzzzzzzzz") }
  let(:other_instance) { create(:automation, :with_button_trigger, name: "aaaaa") }

  describe "#name" do
    it "can be set and read" do
      stubbed_instance.name = "blubs"

      expect(stubbed_instance.name)
        .to eql "blubs"
    end
  end

  describe "#description" do
    it "can be set and read" do
      stubbed_instance.description = "blubs"

      expect(stubbed_instance.description)
        .to eql "blubs"
    end
  end

  describe "validations" do
    it "is invalid with a name longer than 255 chars" do
      stubbed_instance.name = "a" * 256

      expect(stubbed_instance)
        .not_to be_valid
    end

    it "is invalid with a nil name" do
      stubbed_instance.name = nil

      expect(stubbed_instance)
        .not_to be_valid
    end

    it "is invalid with an empty name" do
      stubbed_instance.name = ""

      expect(stubbed_instance)
        .not_to be_valid
    end

    it "is invalid without a trigger" do
      expect(build_stubbed(:automation))
        .not_to be_valid
    end

    it "is invalid with more than one button trigger" do
      automation = build(:automation, :with_button_trigger)
      automation.triggers << Automations::Triggers::Button.new(button_label: "Another button")

      expect(automation)
        .not_to be_valid
    end
  end

  describe ".order_by_name" do
    before do
      instance
      other_instance
    end

    it "returns the actions ordered by name" do
      expect(described_class.order_by_name.to_a)
        .to eql [other_instance, instance]
    end
  end

  describe ".actions" do
    it "is empty initially" do
      expect(stubbed_instance.actions)
        .to be_empty
    end

    it "can be set and read" do
      in_memory_instance.actions = [Automations::Actions::AssignedTo.new(values: [1])]

      expect(in_memory_instance.actions.map { |a| [a.key, a.values] })
        .to contain_exactly([:assigned_to, [1]])
    end

    it "can be persisted" do
      instance.actions = [Automations::Actions::AssignedTo.new(values: [1])]

      instance.save!

      expect(described_class.find(instance.id).actions.map { |a| [a.key, a.values] })
        .to contain_exactly([:assigned_to, [1]])
    end
  end

  describe ".all_actions" do
    it "returns all available actions with the default value initialized" do
      expect(stubbed_instance.all_actions.map { |a| [a.key, a.values] })
        .to include([:assigned_to, []], [:status, []])
    end

    it "returns the activated actions with their selected value and all other with the default value" do
      in_memory_instance.actions = [Automations::Actions::AssignedTo.new(values: [1])]

      expect(in_memory_instance.all_actions.map { |a| [a.key, a.values] })
        .to include([:assigned_to, [1]], [:status, []])
    end

    it "fetches data for login format of user name" do
      create(:user)

      allow(Setting).to receive(:user_format).and_return(:username)

      expect do
        stubbed_instance
          .all_actions
          .select { it.type == :associated_property }
          .each(&:allowed_values)
      end.not_to raise_error
    end
  end

  describe ".conditions" do
    let(:status) { create(:status) }
    let(:role) { create(:project_role) }
    let(:project) { create(:project) }

    it "is empty initially" do
      expect(stubbed_instance.conditions)
        .to be_empty
    end

    it "can be set and read" do
      stubbed_instance.conditions = [Automations::Conditions::Status.new(status.id),
                                     Automations::Conditions::Role.new(role.id)]

      expect(stubbed_instance.conditions.map { |a| [a.key, a.values] })
        .to contain_exactly([:status, [status.id]], [:role, [role.id]])
    end

    it "can be persisted" do
      instance.conditions = [Automations::Conditions::Status.new(status.id),
                             Automations::Conditions::Role.new(role.id)]

      instance.save!

      expect(described_class.find(instance.id).conditions.map { |a| [a.key, a.values] })
        .to contain_exactly([:status, [status.id]], [:role, [role.id]])
    end

    it "existing permissions can be removed" do
      instance.conditions = [Automations::Conditions::Project.new(project.id)]

      instance.save!

      instance.conditions = []

      instance.save!

      expect(described_class.find(instance.id).conditions.map { |a| [a.key, a.values] })
        .to be_empty
    end
  end

  describe "#conditions_fulfilled?" do
    let(:work_package) { instance_double(WorkPackage) }
    let(:user) { instance_double(User) }

    let(:stubbed_condition1) do
      condition = instance_double(Automations::Conditions::Base)
      allow(condition)
        .to receive(:fulfilled_by?)
        .with(work_package, user)
        .and_return(condition1_fulfilled)
      condition
    end
    let(:stubbed_condition2) do
      condition = instance_double(Automations::Conditions::Base)
      allow(condition)
        .to receive(:fulfilled_by?)
        .with(work_package, user)
        .and_return(condition2_fulfilled)
      condition
    end
    let(:condition1_fulfilled) { true }
    let(:condition2_fulfilled) { true }

    before do
      allow(stubbed_instance)
        .to receive(:conditions)
        .and_return [stubbed_condition1, stubbed_condition2]
    end

    context "with all conditions fulfilled" do
      it "is true" do
        expect(stubbed_instance)
          .to be_conditions_fulfilled(work_package, user)
      end
    end

    context "with one condition not fulfilled" do
      let(:condition1_fulfilled) { false }

      it "is false" do
        expect(stubbed_instance)
          .not_to be_conditions_fulfilled(work_package, user)
      end
    end
  end

  describe ".all_conditions" do
    it "returns all available conditions with the default value initialized" do
      expect(stubbed_instance.all_conditions.map { |a| [a.key, a.values] })
        .to contain_exactly([:status, []], [:role, []], [:type, []], [:project, []])
    end
  end

  describe ".with_trigger_types" do
    let!(:status_changed_automation) { create(:automation, :with_status_changed_trigger) }

    before { create(:automation, :with_button_trigger) }

    it "returns only automations with a trigger of one of the given types" do
      expect(described_class.with_trigger_types(["Automations::Triggers::StatusChanged"]))
        .to contain_exactly(status_changed_automation)
    end
  end

  describe "#builtin?" do
    it "is true when an identifier is set" do
      expect(build_stubbed(:automation, identifier: "status_change_artefacts")).to be_builtin
    end

    it "is false without an identifier" do
      expect(build_stubbed(:automation, identifier: nil)).not_to be_builtin
    end
  end
end

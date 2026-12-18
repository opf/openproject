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

FactoryBot.define do
  factory :automation do
    sequence(:name) { |n| "Custom action #{n} - name" }
    sequence(:description) { |n| "Custom action #{n} - description" }

    trait :with_button_trigger do
      after(:build) do |automation|
        next if automation.triggers.any?(Automations::Triggers::Button)

        automation.triggers << build(:button_trigger, automation:, button_label: automation.name)
      end

      after(:stub) do |automation|
        next if automation.triggers.any?(Automations::Triggers::Button)

        automation.triggers = [
          build_stubbed(:button_trigger, automation:, button_label: automation.name)
        ]
      end
    end

    trait :with_status_changed_trigger do
      after(:build) do |automation|
        next if automation.triggers.any?(Automations::Triggers::StatusChanged)

        automation.triggers << build(:status_changed_trigger, automation:)
      end

      after(:stub) do |automation|
        next if automation.triggers.any?(Automations::Triggers::StatusChanged)

        automation.triggers = [build_stubbed(:status_changed_trigger, automation:)]
      end
    end
  end

  factory :button_trigger, class: "Automations::Triggers::Button" do
    button_label { "Run automation" }
  end

  factory :status_changed_trigger, class: "Automations::Triggers::StatusChanged"
end

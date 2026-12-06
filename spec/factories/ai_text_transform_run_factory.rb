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
  factory :ai_text_transform_run, class: "AI::TextTransformRun" do
    user
    action { association :ai_text_action }
    system_prompt { "You are a writing assistant.\n\nFix grammar only." }
    input { "Login page dont work on safari 17, i click submit and nothing happen." }

    trait :instructed do
      action { nil }
      instruction { "Shorten this to one sentence." }
    end

    trait :running do
      status { "running" }
    end

    trait :succeeded do
      status { "succeeded" }
      finished_at { Time.current }
    end

    trait :failed do
      status { "failed" }
      error_message { "Something went wrong" }
      finished_at { Time.current }
    end

    trait :cancelled do
      status { "cancelled" }
      cancel_requested { true }
      finished_at { Time.current }
    end
  end
end

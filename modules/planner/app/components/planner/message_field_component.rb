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

module Planner
  # A single line until something is typed. Then it grows and shows its tools next to the send button.
  class MessageFieldComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers

    def initialize(name:, label:, submit_label:, mentionables_path:, mentions:, input_data: {}, autofocus: false,
                   submit_selector: nil)
      super()
      @name = name
      @label = label
      @submit_label = submit_label
      @mentionables_path = mentionables_path
      @mentions = mentions
      @input_data = input_data
      @autofocus = autofocus
      @submit_selector = submit_selector
    end

    private

    attr_reader :name, :label, :submit_label, :mentionables_path, :input_data, :autofocus, :submit_selector

    def mentions? = @mentions

    def wrapper_data
      {
        controller: "planner--mentions planner--message-tools",
        "planner--mentions-url-value": mentionables_path
      }
    end

    def textarea_data
      input_data.merge("planner--mentions-target": "input", "planner--message-tools-target": "input")
    end

    def tool_arguments(icon, label, action)
      { icon:, scheme: :invisible, size: :small, aria: { label: }, data: { action: "planner--#{action}" },
        test_selector: "planner-message-#{icon}" }
    end
  end
end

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

module WorkPackageTypes
  module NamedReferences
    class StartForm < ApplicationForm
      include Translatable
      include ActionView::RecordIdentifier

      COPY = "copy"
      SCRATCH = "scratch"

      def initialize(model_class:, candidates:, type_record_id: nil, ask_default_status: false)
        super()

        @model_class = model_class
        @candidates = candidates
        @type_record_id = type_record_id
        @ask_default_status = ask_default_status
      end

      form do |start_form|
        start_form.radio_button_group(name: :start,
                                      label: reference_translate("start.label"),
                                      visually_hide_label: true,
                                      data: group_data) do |group|
          if candidates.any?
            group.radio_button(
              value: COPY,
              checked: true,
              label: reference_translate("start.copy.label"),
              caption: reference_translate("start.copy.caption"),
              data: {
                "named-references--start-choice-target": "copyRadio",
                test_selector: "#{dom_class(model_class)}-start-copy"
              }
            ) do |radio|
              radio.nested_form(
                classes: "mt-1",
                data: { "named-references--start-choice-target": "copySource" }
              ) do |builder|
                CopySourceForm.new(builder, model_class:, candidates:, selected: candidates.first.id, type_record_id:)
              end
            end
          end

          group.radio_button(
            value: SCRATCH,
            checked: candidates.empty?,
            label: reference_translate("start.scratch.label"),
            caption: reference_translate("start.scratch.caption"),
            data: { test_selector: "#{dom_class(model_class)}-start-scratch" }
          ) do |radio|
            next unless ask_default_status

            radio.nested_form(
              classes: "mt-1",
              data: { "named-references--start-choice-target": "scratchDetails" }
            ) { |builder| DefaultStatusForm.new(builder) }
          end
        end
      end

      private

      attr_reader :model_class, :candidates, :type_record_id, :ask_default_status

      def group_data
        {
          controller: "named-references--start-choice",
          action: "change->named-references--start-choice#toggle"
        }
      end
    end
  end
end

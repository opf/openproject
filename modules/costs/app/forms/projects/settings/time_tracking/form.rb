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

module Projects::Settings::TimeTracking
  class Form < ApplicationForm
    form do |f|
      f.group(data: { controller: "show-when-value-selected disable-when-value-selected" }) do |group|
        group.radio_button_group(
          name: :logged_time_reduces_remaining_work,
          label: I18n.t("cost_types.settings.time_tracking.logged_time_reduces_remaining_work")
        ) do |radios|
          radios.radio_button(
            value: "never",
            checked: model.logged_time_reduces_remaining_work_never?,
            disabled: status_based_mode?,
            label: I18n.t("cost_types.settings.time_tracking.logged_time_reduces_remaining_work_options.never.label"),
            caption: I18n.t("cost_types.settings.time_tracking.logged_time_reduces_remaining_work_options.never.caption"),
            data: mode_cause_data
          )
          radios.radio_button(
            value: "always",
            checked: model.logged_time_reduces_remaining_work_always?,
            disabled: status_based_mode?,
            label: I18n.t("cost_types.settings.time_tracking.logged_time_reduces_remaining_work_options.always.label"),
            caption: I18n.t("cost_types.settings.time_tracking.logged_time_reduces_remaining_work_options.always.caption"),
            data: mode_cause_data
          )
          radios.radio_button(
            value: "ask",
            checked: model.logged_time_reduces_remaining_work_ask?,
            disabled: status_based_mode?,
            label: I18n.t("cost_types.settings.time_tracking.logged_time_reduces_remaining_work_options.ask.label"),
            caption: I18n.t("cost_types.settings.time_tracking.logged_time_reduces_remaining_work_options.ask.caption"),
            data: mode_cause_data
          ) do |radio|
            radio.nested_form(
              hidden: !model.logged_time_reduces_remaining_work_ask?,
              data: {
                show_when_value_selected_target: "effect",
                target_name: "logged_time_reduces_remaining_work",
                value: "ask"
              }
            ) do |builder|
              ReduceByDefaultForm.new(builder, disabled: status_based_mode?)
            end
          end
        end

        group.check_box(
          name: :remaining_work_read_only,
          label: I18n.t("cost_types.settings.time_tracking.remaining_work_read_only"),
          caption: I18n.t("cost_types.settings.time_tracking.remaining_work_read_only_caption"),
          checked: model.remaining_work_read_only?,
          disabled: status_based_mode? || model.logged_time_reduces_remaining_work_never?,
          data: {
            disable_when_value_selected_target: "effect",
            target_name: "logged_time_reduces_remaining_work",
            not_value: "never"
          }
        )
      end

      f.submit(name: :submit, label: I18n.t(:button_save), scheme: :primary, disabled: status_based_mode?)
    end

    private

    def status_based_mode?
      WorkPackage.status_based_mode?
    end

    def mode_cause_data
      {
        show_when_value_selected_target: "cause",
        disable_when_value_selected_target: "cause",
        target_name: "logged_time_reduces_remaining_work"
      }
    end
  end
end

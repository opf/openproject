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

module LlmConnections
  class SetupForm < ApplicationForm
    include ::InferenceProviders::FormFields

    def initialize(features_enabled:)
      super()
      @features_enabled = features_enabled
    end

    form do |f|
      f.check_box(
        name: :llm_features_enabled,
        label: LlmConnection.human_attribute_name(:llm_features_enabled),
        caption: features_caption,
        value: "1",
        checked: features_enabled,
        disabled: !Setting.llm_features_enabled_writable?,
        scope_name_to_model: false,
        scope_id_to_model: false,
        data: { target_name: "llm_features_enabled", show_when_checked_target: "cause" }
      )

      f.fieldset_group(
        title: I18n.t("admin.llm_connections.form.server_group"),
        hidden: !features_enabled,
        data: {
          target_name: "llm_features_enabled",
          show_when_checked_target: "effect",
          show_when: "checked"
        }
      ) do |server|
        provider_fields(server, autofocus: false)
      end

      if features_enabled
        f.submit(**save_button)
      else
        f.submit(**save_button_toggled_by_checkbox)
      end
    end

    private

    attr_reader :features_enabled

    def save_button
      {
        name: :submit,
        label: I18n.t(:button_save),
        scheme: :primary,
        data: { "llm--connection-form-target": "submitButton" }
      }
    end

    # Primer wraps the input in an element the toggle cannot reach, so the
    # class sits on the button itself.
    def save_button_toggled_by_checkbox
      save_button.deep_merge(
        classes: "d-none",
        data: {
          target_name: "llm_features_enabled",
          show_when_checked_target: "effect",
          show_when: "checked",
          visibility_class: "d-none"
        }
      )
    end

    def features_caption
      return I18n.t("admin.llm_connections.form.llm_features_enabled_caption_env") unless Setting.llm_features_enabled_writable?

      I18n.t("admin.llm_connections.form.llm_features_enabled_caption")
    end
  end
end

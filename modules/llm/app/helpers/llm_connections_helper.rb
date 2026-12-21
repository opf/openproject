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

module LlmConnectionsHelper
  # The tabs of the LLM settings page. With the AI features switched off or no
  # provider stored there is nothing to configure beyond the settings themselves,
  # and a single tab says nothing, so the nav stays empty until then.
  def llm_settings_tabs
    return [] unless LlmConnection.available?

    [
      { name: "connection", path: llm_connection_path, label: t("admin.llm_connections.tabs.connection") },
      { name: "models", path: llm_models_path, label: t("admin.llm_connections.tabs.models") }
    ]
  end

  def llm_switch_action(header)
    enabled = Setting.llm_features_enabled?
    label = t("admin.llm_connections.switch.#{enabled ? :disable : :enable}")
    icon = enabled ? :"no-entry" : :"sparkle-fill"

    header.with_action_button(
      scheme: enabled ? :danger : :primary,
      mobile_icon: icon,
      mobile_label: label,
      test_selector: "llm-connection--switch",
      **llm_switch_target(enabled)
    ) do |button|
      button.with_leading_visual_icon(icon:)
      unless Setting.llm_features_enabled_writable?
        button.with_tooltip(text: t("admin.llm_connections.form.llm_features_enabled_caption_env"), type: :description)
      end
      label
    end
  end

  private

  # The environment can fix the switch. The button then stays focusable so that
  # its tooltip can say so.
  def llm_switch_target(enabled)
    return { inactive: true, type: :button, aria: { disabled: true } } unless Setting.llm_features_enabled_writable?

    if enabled
      { tag: :a, href: disable_dialog_llm_connection_path, data: { controller: "async-dialog" } }
    else
      { tag: :a,
        href: llm_connection_path(llm_connection: { llm_features_enabled: "1" }),
        data: { turbo_method: :patch } }
    end
  end
end

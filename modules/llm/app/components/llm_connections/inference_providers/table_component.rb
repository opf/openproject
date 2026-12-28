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
  module InferenceProviders
    class TableComponent < OpPrimer::BorderBoxTableComponent
      options :activity

      columns :title, :base_url, :api_format, :api_key, :health

      main_column :title, :base_url, :health

      mobile_columns :title, :api_format, :health

      mobile_labels :api_format, :health

      def has_actions? = true

      def has_footer? = false

      def blank_title = I18n.t("admin.inference_providers.box.empty_title")

      def blank_description = I18n.t("admin.inference_providers.box.empty_description")

      def blank_icon = :server

      def render_blank_slate
        render(Primer::Beta::Blankslate.new(border: false)) do |component|
          component.with_visual_icon(icon: blank_icon, size: :medium)
          component.with_heading(tag: :h2) { blank_title }
          component.with_description { blank_description }
          component.with_primary_action(href: new_inference_provider_path,
                                        aria: { label: I18n.t("admin.inference_providers.box.new_label") },
                                        test_selector: "llm-inference-provider--blank-new-button") do |button|
            button.with_leading_visual_icon(icon: :plus)
            I18n.t("admin.inference_providers.box.new")
          end
        end
      end

      def mobile_title = I18n.t("admin.inference_providers.box.title")

      def headers
        [
          [:title, { caption: InferenceProvider.human_attribute_name(:title) }],
          [:base_url, { caption: InferenceProvider.human_attribute_name(:base_url) }],
          [:api_format, { caption: InferenceProvider.human_attribute_name(:api_format) }],
          [:api_key, { caption: InferenceProvider.human_attribute_name(:api_key) }],
          [:health, { caption: I18n.t("admin.inference_providers.health.caption") }]
        ]
      end
    end
  end
end

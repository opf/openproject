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
module Webhooks
  module Outgoing
    class WebhookForm < ApplicationForm
      PROJECTS_TARGET_NAME = "webhook_project_ids"

      form do |f|
        f.fieldset_group(title: I18n.t(:label_general), description: introduction) do |details|
          details.text_field(
            name: :name,
            label: ::Webhooks::Webhook.human_attribute_name(:name),
            required: true,
            input_width: :medium
          )

          details.text_field(
            name: :url,
            type: :url,
            label: ::Webhooks::Webhook.human_attribute_name(:url),
            required: true,
            input_width: :large
          )

          details.text_area(
            name: :description,
            label: ::Webhooks::Webhook.human_attribute_name(:description),
            placeholder: I18n.t("webhooks.outgoing.form.description.placeholder"),
            input_width: :large
          )

          details.text_field(
            name: :secret,
            label: ::Webhooks::Webhook.human_attribute_name(:secret),
            caption: I18n.t("webhooks.outgoing.form.secret.description"),
            input_width: :large
          )

          details.check_box(
            name: :enabled,
            label: ::Webhooks::Webhook.human_attribute_name(:enabled),
            caption: I18n.t("webhooks.outgoing.form.enabled.description")
          )
        end

        f.fieldset_group(
          title: I18n.t("webhooks.outgoing.form.events.title"),
          description: I18n.t("webhooks.outgoing.form.events.description")
        ) do |events|
          OpenProject::Webhooks::EventResources.available_events_map.each do |resource_label, resource_events|
            events.check_box_group(name: :events, label: resource_label) do |group|
              resource_events.each do |key, label|
                group.check_box(
                  value: key,
                  label:,
                  checked: event_names.include?(key),
                  data: { checkable_target: "checkbox" }
                )
              end
            end
          end
        end

        f.fieldset_group(
          title: I18n.t("webhooks.outgoing.form.project_ids.title"),
          description: I18n.t("webhooks.outgoing.form.project_ids.description")
        ) do |projects|
          projects.radio_button_group(
            name: :project_ids,
            label: I18n.t("webhooks.outgoing.form.project_ids.title"),
            visually_hide_label: true
          ) do |group|
            group.radio_button(
              value: "all",
              label: I18n.t("webhooks.outgoing.form.project_ids.all"),
              checked: model.all_projects?,
              data: projects_cause_data
            )

            group.radio_button(
              value: "selection",
              label: I18n.t("webhooks.outgoing.form.project_ids.selected"),
              checked: !model.all_projects?,
              data: projects_cause_data
            ) do |radio|
              radio.nested_form(
                hidden: model.all_projects?,
                data: {
                  show_when_value_selected_target: "effect",
                  target_name: PROJECTS_TARGET_NAME,
                  value: "selection"
                }
              ) do |builder|
                SelectedProjectsForm.new(builder)
              end
            end
          end
        end

        f.submit(
          name: :submit,
          label: model.persisted? ? I18n.t(:button_save) : I18n.t(:button_create),
          scheme: :primary
        )
      end

      private

      def introduction
        helpers.safe_join(
          [
            I18n.t("webhooks.outgoing.form.introduction"),
            render(Primer::Beta::Link.new(href: OpenProject::Static::Links.url_for(:api_docs), underline: true)) { I18n.t("webhooks.outgoing.form.apiv3_doc_url") }
          ],
          " "
        )
      end

      def event_names
        @event_names ||= model.event_names
      end

      def projects_cause_data
        { show_when_value_selected_target: "cause", target_name: PROJECTS_TARGET_NAME }
      end
    end
  end
end

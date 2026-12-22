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

module ::Webhooks
  module Outgoing
    module Webhooks
      class RowComponent < OpPrimer::BorderBoxRowComponent
        alias_method :webhook, :model

        delegate :event_names, to: :webhook

        def row_data
          { test_selector: "webhook-row-#{webhook.id}" }
        end

        def name
          render(Primer::Beta::Link.new(href: admin_outgoing_webhook_path(webhook), font_weight: :bold)) { webhook.name }
        end

        def enabled
          checkmark(
            webhook.enabled?,
            checked_alt_text: t("webhooks.outgoing.status.enabled"),
            unchecked_alt_text: t("webhooks.outgoing.status.disabled")
          )
        end

        def events
          return render_warning(t(:"webhooks.outgoing.label_x_events", count: 0).capitalize) if event_names.empty?

          event_names
            .map { OpenProject::Webhooks::EventResources.lookup_resource_name(it) }
            .group_by(&:first)
            .transform_values { |pairs| pairs.map(&:last).sort }
            .then { render_events_list(it) }
        end

        def selected_projects
          return t(:"webhooks.outgoing.form.project_ids.all") if webhook.all_projects?
          return render_warning(t(:label_x_projects, count: 0).capitalize) if webhook.projects.empty?

          t(:label_x_projects, count: webhook.projects.size)
        end

        def button_links
          [action_menu]
        end

        private

        def action_menu
          render(Primer::Alpha::ActionMenu.new(anchor_align: :end, test_selector: "webhook-row-menu")) do |menu|
            menu.with_show_button(icon: "kebab-horizontal", "aria-label": t(:label_more), scheme: :invisible, size: :small)

            menu.with_item(label: t(:button_edit), tag: :a, href: edit_admin_outgoing_webhook_path(webhook)) do |item|
              item.with_leading_visual_icon(icon: :pencil)
            end

            menu.with_item(
              label: t(:button_delete),
              scheme: :danger,
              tag: :a,
              href: admin_outgoing_webhook_path(webhook),
              content_arguments: {
                data: {
                  turbo_method: :delete,
                  turbo_confirm: t(:text_are_you_sure)
                }
              }
            ) do |item|
              item.with_leading_visual_icon(icon: :trash)
            end
          end
        end

        def render_warning(text)
          render Primer::OpenProject::InlineMessage.new(scheme: :warning).with_content(text)
        end

        def render_events_list(items)
          render(OpPrimer::ListComponent.new) do |list|
            items.each do |resource, events|
              list.with_item do
                component_collection do |list_item_parts|
                  list_item_parts.with_component(Primer::Beta::Text.new.with_content(resource))
                  list_item_parts.with_component(Primer::Beta::Text.new(font_size: :small, color: :muted)) do
                    events.join(t(:"support.array.words_connector", default: ", ")).then { "(#{it})" }
                  end
                end
              end
            end
          end
        end
      end
    end
  end
end

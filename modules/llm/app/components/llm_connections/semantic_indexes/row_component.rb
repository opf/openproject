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
  module SemanticIndexes
    class RowComponent < OpPrimer::BorderBoxRowComponent
      alias_method :semantic_index, :model

      delegate :model_id, :context_token_length, :embedding_vector_dimensions, to: :semantic_index

      STATE_LABEL_SCHEMES = {
        "not_indexed" => :secondary,
        "indexing" => :attention,
        "ready" => :success,
        "failed" => :danger
      }.freeze

      def row_css_id
        "llm-semantic-index-row-#{semantic_index.id}"
      end

      def row_data
        { test_selector: "llm-semantic-index--row-#{semantic_index.id}" }
      end

      def title
        safe_join(
          [
            render(Primer::Beta::Text.new(font_weight: :bold, mr: 2)) { semantic_index.title },
            active_label,
            description
          ].compact
        )
      end

      def column_css_class(column)
        return "#{super} -no-ellipsis" if column == :status

        super
      end

      def status
        safe_join([status_line, progress_percentage, failed_work_packages, error_message].compact)
      end

      def automatic_indexing
        state = semantic_index.automatic_updates? ? :enabled : :disabled

        render(Primer::Beta::Text.new(test_selector: "llm-semantic-index--automatic-indexing-#{semantic_index.id}")) do
          I18n.t("admin.semantic_indexes.automatic_indexing.#{state}")
        end
      end

      def button_links
        [activate_button, start_indexing_button, stop_indexing_button, action_menu].compact
      end

      private

      def active? = semantic_index.persisted? && semantic_index.id == table.active_semantic_index_id

      def active_label
        return unless active?

        render(Primer::Beta::Label.new(scheme: :accent, test_selector: "llm-semantic-index--active-label")) do
          I18n.t("admin.semantic_indexes.active")
        end
      end

      def activate_button
        return if active?

        render(
          Primer::Beta::Button.new(
            size: :small,
            tag: :a,
            href: activation_dialog_semantic_index_path(semantic_index),
            data: { controller: "async-dialog" },
            test_selector: "llm-semantic-index--activate-#{semantic_index.id}"
          )
        ) { I18n.t("admin.semantic_indexes.activate.button") }
      end

      def description
        return if semantic_index.description.blank?

        render(Primer::Beta::Text.new(tag: :div, color: :muted, font_size: :small, classes: "ellipsis")) do
          semantic_index.description
        end
      end

      def status_line
        render(Primer::Box.new(display: :flex, align_items: :center, flex_wrap: :wrap, classes: "gap-2")) do
          safe_join([status_label, progress_bar].compact)
        end
      end

      def status_label
        render(Primer::Beta::Label.new(scheme: STATE_LABEL_SCHEMES.fetch(semantic_index.status))) do
          I18n.t("admin.semantic_indexes.states.#{semantic_index.status}")
        end
      end

      def indexing_progress
        return unless OpenProject::Llm::Pgvector.available?

        @indexing_progress ||= Llm::IndexingProgress.new(semantic_index)
      end

      def progress_bar
        return unless indexing_progress

        render(Primer::Beta::ProgressBar.new(size: :small, flex: 1, style: "min-width: 10rem",
                                             test_selector: "llm-semantic-index--progress-#{semantic_index.id}")) do |bar|
          bar.with_item(percentage: indexing_progress.percentage(indexing_progress.indexed_count), bg: :success_emphasis)
          bar.with_item(percentage: indexing_progress.percentage(indexing_progress.failed_count), bg: :danger_emphasis)
        end
      end

      def progress_percentage
        return unless indexing_progress

        render(Primer::Beta::Text.new(tag: :div, color: :subtle, font_size: :small, mt: 1)) do
          percentage = indexing_progress.percentage(indexing_progress.done_count)
          I18n.t("admin.semantic_indexes.indexing.progress", percentage:)
        end
      end

      def start_indexing_button
        return unless semantic_index.indexable?

        helpers.form_with(url: start_indexing_semantic_index_path(semantic_index),
                          method: :post,
                          class: "d-inline-block") do
          render(
            Primer::Beta::Button.new(
              type: :submit,
              size: :small,
              test_selector: "llm-semantic-index--start-indexing-#{semantic_index.id}"
            )
          ) do |button|
            button.with_leading_visual_icon(icon: semantic_index.status == "not_indexed" ? :play : :sync)
            I18n.t(semantic_index.status, scope: "admin.semantic_indexes.start_indexing.button")
          end
        end
      end

      def stop_indexing_button
        return unless semantic_index.indexing?

        helpers.form_with(url: stop_indexing_semantic_index_path(semantic_index),
                          method: :post,
                          class: "d-inline-block") do
          render(
            Primer::Beta::Button.new(
              type: :submit,
              size: :small,
              scheme: :danger,
              test_selector: "llm-semantic-index--stop-indexing-#{semantic_index.id}"
            )
          ) do |button|
            button.with_leading_visual_icon(icon: :stop)
            I18n.t("admin.semantic_indexes.stop_indexing.button")
          end
        end
      end

      def failed_work_packages
        count = indexing_progress&.failed_count.to_i
        return if count.zero?

        failure_message(I18n.t("admin.semantic_indexes.indexing.failed_work_packages", count:))
      end

      def error_message
        return if semantic_index.error_message.blank?

        failure_message(semantic_index.error_message)
      end

      def failure_message(text)
        render(Primer::Beta::Text.new(tag: :div, color: :danger, font_size: :small, mt: 1)) { text }
      end

      def action_menu
        render(Primer::Alpha::ActionMenu.new(anchor_align: :end,
                                             test_selector: "llm-semantic-index--menu-#{semantic_index.id}")) do |menu|
          menu.with_show_button(icon: "kebab-horizontal", "aria-label": I18n.t(:label_more), scheme: :invisible, size: :small)

          edit_item(menu)
          toggle_automatic_indexing_item(menu)
          menu.with_divider
          delete_item(menu)
        end
      end

      def toggle_automatic_indexing_item(menu)
        if semantic_index.automatic_updates?
          menu.with_item(
            label: I18n.t("admin.semantic_indexes.menu.disable_automatic_indexing"),
            tag: :a,
            href: toggle_automatic_indexing_semantic_index_path(semantic_index),
            content_arguments: { data: { turbo_method: :post,
                                         test_selector: "llm-semantic-index--disable-automatic-indexing-#{semantic_index.id}" } }
          ) do |item|
            item.with_leading_visual_icon(icon: :"circle-slash")
          end
        else
          menu.with_item(
            label: I18n.t("admin.semantic_indexes.menu.enable_automatic_indexing"),
            tag: :a,
            href: toggle_automatic_indexing_semantic_index_path(semantic_index),
            content_arguments: { data: { turbo_method: :post,
                                         test_selector: "llm-semantic-index--enable-automatic-indexing-#{semantic_index.id}" } }
          ) do |item|
            item.with_leading_visual_icon(icon: :"check-circle")
          end
        end
      end

      def edit_item(menu)
        menu.with_item(
          label: I18n.t(:button_edit),
          tag: :a,
          href: edit_dialog_semantic_index_path(semantic_index),
          content_arguments: { data: { controller: "async-dialog" } }
        ) do |item|
          item.with_leading_visual_icon(icon: :pencil)
        end
      end

      def delete_locked? = active? || semantic_index.indexing?

      def delete_item(menu)
        return locked_delete_item(menu) if delete_locked?

        menu.with_item(
          label: I18n.t("admin.semantic_indexes.menu.delete"),
          tag: :a,
          href: deletion_dialog_semantic_index_path(semantic_index),
          scheme: :danger,
          content_arguments: { data: { controller: "async-dialog" } }
        ) do |item|
          item.with_leading_visual_icon(icon: :trash)
        end
      end

      def locked_delete_item(menu)
        menu.with_item(
          label: I18n.t("admin.semantic_indexes.menu.delete"),
          tag: :a,
          href: deletion_dialog_semantic_index_path(semantic_index),
          scheme: :default,
          disabled: true,
          content_arguments: { data: { controller: "async-dialog" } }
        ) do |item|
          item.with_leading_visual_icon(icon: :trash)
          item.with_tooltip(text: locked_delete_tooltip)
        end
      end

      def locked_delete_tooltip
        return I18n.t("admin.semantic_indexes.menu.locked_while_active") if active?

        I18n.t("admin.semantic_indexes.menu.locked_while_indexing")
      end
    end
  end
end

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
    class StatusComponent < ApplicationComponent
      include OpTurbo::Streamable

      alias_method :semantic_index, :model

      STATE_LABEL_SCHEMES = {
        "not_indexed" => :secondary,
        "indexing" => :attention,
        "ready" => :success,
        "failed" => :danger
      }.freeze

      def call
        # The status column is multi-line so we opt out of the cell ellipsis (-no-ellipsis).
        # We add a clipping wrapper to prevent overflows.
        component_wrapper(style: "min-width: 0; overflow: hidden") do
          safe_join([status_line, progress_percentage, failed_work_packages, error_message].compact)
        end
      end

      def wrapper_uniq_by = semantic_index.id

      private

      def status_line
        render(Primer::Box.new(display: :flex, align_items: :center, flex_wrap: :wrap, classes: "gap-2")) do
          safe_join([status_label, progress_bar].compact)
        end
      end

      def status_label
        status = semantic_index.status

        render(Primer::Beta::Label.new(scheme: STATE_LABEL_SCHEMES.fetch(status))) do
          I18n.t("admin.semantic_indexes.states.#{status}")
        end
      end

      def indexing_progress
        return unless OpenProject::Llm::Pgvector.available?

        @indexing_progress ||= Llm::IndexingProgress.new(semantic_index)
      end

      def progress_bar
        return unless indexing_progress

        render(Primer::Beta::ProgressBar.new(size: :small, style: "width: 10rem",
                                             test_selector: "llm-semantic-index--progress-#{semantic_index.id}")) do |bar|
          add_progress_item(bar, indexing_progress.indexed_percentage, :success_emphasis)
          add_progress_item(bar, indexing_progress.failed_percentage, :danger_emphasis)
          bar.with_item(percentage: 0) if indexing_progress.done_percentage.zero?
        end
      end

      def add_progress_item(bar, percentage, background)
        return if percentage.zero?

        bar.with_item(percentage:, bg: background)
      end

      def progress_percentage
        return unless indexing_progress

        render(Primer::Beta::Text.new(tag: :div, color: :subtle, font_size: :small, mt: 1)) do
          percentage = indexing_progress.done_percentage
          I18n.t("admin.semantic_indexes.indexing.progress", percentage:)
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
    end
  end
end

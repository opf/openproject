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
  # Remembers the passage of a work package's description or of a comment that a to-do was created from.
  # The passage is found again when it is displayed, so the text itself is never changed.
  class TextAnchor < ApplicationRecord
    self.table_name = "planner_text_anchors"

    MAX_QUOTE_LENGTH = 2000
    CONTEXT_LENGTH = 64

    belongs_to :task_link
    belongs_to :journal, optional: true

    enum :place, { description: "description", comment: "comment" }, prefix: :in, validate: true

    validates :quote, presence: true, length: { maximum: MAX_QUOTE_LENGTH }
    validates :prefix, :suffix, length: { maximum: CONTEXT_LENGTH }
    validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :journal, presence: true, if: :in_comment?, on: :create

    def self.for(work_package, attributes)
      place, journal_id, quote, prefix, suffix, position =
        attributes.to_h.symbolize_keys.values_at(:place, :journal_id, :quote, :prefix, :suffix, :position)
      journal = work_package.journals.internal_visible.find_by(id: journal_id) if place == "comment"
      source = journal ? journal.notes : work_package.description

      new(place:, journal:, quote:, prefix: prefix.to_s, suffix: suffix.to_s, position:, source_digest: digest(source))
    end

    # By the id of the to-do.
    def self.by_task_id(user:, tasks:)
      joins(:task_link)
        .where(planner_task_links: { user_id: user.id, task_id: tasks.map(&:id) })
        .includes(:journal, task_link: { work_package: :project })
        .index_by { it.task_link.task_id }
    end

    # The to-do with the given id, provided the user can also see the text it is about.
    def self.link_to_show(task_id, user:)
      return unless user.logged? && OpenProject::FeatureDecisions.planner_active?

      task = WorkPackage.visible(user).find_by_display_id(task_id.to_s)
      return unless task&.project&.personal_workspace?

      TaskLink
        .accessible_to(user)
        .where.associated(:text_anchor)
        .find_by(task:, work_package_id: WorkPackage.visible(user).select(:id))
    end

    def self.digest(text) = Digest::SHA256.hexdigest(text.to_s)

    def location
      { work_package_id: task_link.work_package.display_id, tab: in_comment? ? "activity" : "overview",
        planner_todo: task_link.task_id }
    end

    # The text was edited, and the passage with it.
    def follow(attributes)
      update(**attributes.to_h.symbolize_keys.slice(:quote, :prefix, :suffix, :position),
             source_digest: self.class.digest(source))
    end

    def changed_since?
      return false if self.class.digest(source) == source_digest

      without_spaces(displayed_source).exclude?(without_spaces(quote))
    end

    private

    def source = in_comment? ? journal&.notes : task_link.work_package.description

    def displayed_source
      return "" if source.blank?

      work_package = task_link.work_package
      html = OpenProject::TextFormatting::Renderer.format_text(source, object: work_package, project: work_package.project)

      Nokogiri::HTML5.fragment(html).text
    end

    def without_spaces(text) = text.gsub(/[[:space:]]+/, "")
  end
end

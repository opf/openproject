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
  # Remembers the passage of a work package's description, of a comment or of a message that a
  # discussion or a to-do is about.
  # The passage is found again when it is displayed, so the text itself is never changed.
  class TextAnchor < ApplicationRecord
    self.table_name = "planner_text_anchors"

    MAX_QUOTE_LENGTH = 2000
    CONTEXT_LENGTH = 64

    belongs_to :discussion, optional: true
    belongs_to :task_link, optional: true
    belongs_to :journal, optional: true
    belongs_to :message, optional: true

    enum :place, { description: "description", comment: "comment", message: "message" }, prefix: :in, validate: true

    validates :quote, presence: true, length: { maximum: MAX_QUOTE_LENGTH }
    validates :prefix, :suffix, length: { maximum: CONTEXT_LENGTH }
    validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :journal, presence: true, if: :in_comment?, on: :create
    validates :message, presence: true, if: :in_message?, on: :create

    def self.for(work_package, attributes)
      place, journal_id, message_id, quote, prefix, suffix, position =
        attributes.to_h.symbolize_keys.values_at(:place, :journal_id, :message_id, :quote, :prefix, :suffix, :position)
      journal = work_package.journals.internal_visible.find_by(id: journal_id) if place == "comment"
      message = work_package_message(work_package, message_id) if place == "message"
      source = journal&.notes || message&.text || work_package.description

      new(place:, journal:, message:, quote:, prefix: prefix.to_s, suffix: suffix.to_s, position:, source_digest: digest(source))
    end

    def self.work_package_message(work_package, id)
      Message.visible.joins(:discussion).find_by(id:, planner_discussions: { work_package_id: work_package.id })
    end
    private_class_method :work_package_message

    # By the id of the to-do.
    def self.by_task_id(user:, tasks:)
      where(task_link: TaskLink.with_visible_text(user).where(task_id: tasks.map(&:id)))
        .includes(:journal, message: { discussion: %i[work_package text_anchor] }, task_link: { work_package: :project })
        .index_by { it.task_link.task_id }
    end

    def self.readable_by(user)
      where
        .not(id: hidden_from(user).select(:id))
        .and(where.not(place: "message").or(where(message_id: Message.visible(user).select(:id))))
    end

    # Leaves out messages: whether they can be seen depends on their discussion, whose visibility relies on this.
    def self.hidden_from(user)
      anchors = in_comment.left_joins(:journal)
      readable = WorkPackage.where(project_id: projects_with_internal_comments(user).select(:id))

      anchors
        .where(journals: { id: nil })
        .or(anchors.where(journals: { internal: true }).where.not(journals: { journable_id: readable.select(:id) }))
    end

    def self.projects_with_internal_comments(user)
      return Project.none unless EnterpriseToken.allows_to?(:internal_comments)

      Project.allowed_to(user, :view_internal_comments).where(%q(projects.settings @> '{"enabled_internal_comments": true}'))
    end
    private_class_method :projects_with_internal_comments

    def self.digest(text) = Digest::SHA256.hexdigest(text.to_s)

    def work_package = (discussion || task_link).work_package

    def key = discussion_id || "todo-#{task_link_id}"

    # Messages are shown with the passage their discussion is about.
    def shown_with = in_message? ? message.discussion.text_anchor : self

    def explanation
      text = [("[...]" if prefix.present?), quote.squish, ("[...]" if suffix.present?)].compact.join(" ")

      I18n.t(place, scope: "planner.context", text:)
    end

    def commentable_by?(user)
      if journal&.internal?
        user.allowed_in_project?(:add_internal_comments, work_package.project)
      else
        user.allowed_in_work_package?(:add_work_package_comments, work_package)
      end
    end

    # The text was edited, and the passage with it. Others than the author can't move it out of the text.
    def follow(attributes, trusted: true)
      assign_attributes(**attributes.to_h.symbolize_keys.slice(:quote, :prefix, :suffix, :position))
      return false if !trusted && !quote_displayed?

      update(source_digest: self.class.digest(source))
    end

    def changed_since?
      return false if self.class.digest(source) == source_digest

      !quote_displayed?
    end

    private

    def quote_displayed? = without_spaces(displayed_source).include?(without_spaces(quote.to_s))

    def source
      case place
      when "comment" then journal&.notes
      when "message" then message&.text
      else work_package.description
      end
    end

    def displayed_source
      return "" if source.blank?

      html = OpenProject::TextFormatting::Renderer.format_text(source, object: work_package, project: work_package.project)

      Nokogiri::HTML5.fragment(html).text
    end

    def without_spaces(text) = text.gsub(/[[:space:]]+/, "")
  end
end

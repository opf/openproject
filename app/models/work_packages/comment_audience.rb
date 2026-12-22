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

module WorkPackages
  class CommentAudience
    Confirmation = Data.define(:title, :description, :button_text)

    def key = raise(SubclassResponsibilityError)

    def label = raise(SubclassResponsibilityError)

    def description = raise(SubclassResponsibilityError)

    def icon = raise(SubclassResponsibilityError)

    def internal? = false

    def highlight = nil

    # Asked for when switching from an internal comment to this audience.
    def confirmation = nil

    def help_url = nil

    def available?(**) = false

    def editable? = true

    # Errors are logged, the comment stays in any case.
    def deliver(_journal) = nil

    # A component shown above the text of a comment for this audience, nil for none.
    def comment_details(_journal, user:) = nil # rubocop:disable Lint/UnusedMethodArgument

    # A component shown below the comment editor while this audience is picked, nil for none.
    def composer_details(work_package:) = nil # rubocop:disable Lint/UnusedMethodArgument

    # How the comment was delivered to this audience, nil if it wasn't sent through it.
    def delivery(_journal) = nil

    def redeliverable?(_journal, user:) = false # rubocop:disable Lint/UnusedMethodArgument

    # Sends a comment again on behalf of the user, after its delivery failed for good. Returns a ServiceResult.
    def redeliver(_journal, user:) = raise(SubclassResponsibilityError)

    # How a delivery recorded as a Journal::CausedByCommentDelivery reads, nil if unknown.
    def recorded_delivery(_cause) = nil

    # Comments whose delivery changed after the given time, so the activity can show the new state.
    def delivery_changed_journal_ids(work_package:, since:) = [] # rubocop:disable Lint/UnusedMethodArgument
  end
end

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
  module ActivitiesTab
    module Journals
      class ItemComponent::Show < ApplicationComponent
        include ApplicationHelper
        include AvatarHelper
        include JournalFormatter
        include OpPrimer::ComponentHelpers
        include OpTurbo::Streamable

        def initialize(journal:, filter:, grouped_emoji_reactions:)
          super

          @journal = journal
          @filter = filter
          @grouped_emoji_reactions = grouped_emoji_reactions
        end

        def comment_details
          return @comment_details if defined?(@comment_details)

          @comment_details = WorkPackages::CommentAudiences.of(journal).comment_details(journal, user: User.current)
        end

        def menu_id
          ItemComponent::AddReactions.menu_id(journal)
        end

        def reactable?
          ItemComponent::AddReactions.new(journal:, grouped_emoji_reactions: {}).render?
        end

        private

        attr_reader :journal, :filter, :grouped_emoji_reactions

        def wrapper_uniq_by
          journal.id
        end
      end
    end
  end
end

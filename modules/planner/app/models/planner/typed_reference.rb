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
  # A work package mentioned as #123 or #PROJ-123 while typing a to-do. It becomes the to-do's link, so it
  # is taken out of the text unless it is part of a sentence.
  class TypedReference
    PATTERN = /(?<![\w#])\#{1,3}(#{WorkPackage::SemanticIdentifier::SEMANTIC_ID_PATTERN.source}|\d+)\b/

    def initialize(text)
      @text = text.to_s.strip
    end

    def work_package_for(user)
      WorkPackage.visible(user).find_by_display_id(display_id) if display_id
    end

    def remaining_text
      reference = /(?<![\w#])\#{1,3}#{Regexp.escape(display_id)}\b/

      text.sub(/\A#{reference}\s*|\s*#{reference}\z/, "")
    end

    private

    attr_reader :text

    def display_id = text[PATTERN, 1]
  end
end

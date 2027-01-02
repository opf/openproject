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

module OpenProject
  module Common
    class MenuItemLabelComponent < ApplicationComponent
      def initialize(caption:, lang: nil, enterprise: false, badge: nil, favorited: false)
        super()
        @caption = caption
        @lang = lang
        @enterprise = enterprise
        @badge = badge
        @favorited = favorited
      end

      def render?
        !plain?
      end

      def item_arguments
        return { label_arguments: { display: :flex, align_items: :center } } unless plain?

        { label: caption, label_arguments: { lang: }.compact }
      end

      private

      attr_reader :caption, :lang, :enterprise, :badge, :favorited

      def plain?
        !enterprise && !favorited && badge.blank?
      end
    end
  end
end

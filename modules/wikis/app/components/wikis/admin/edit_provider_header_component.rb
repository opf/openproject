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

module Wikis
  module Admin
    class EditProviderHeaderComponent < ApplicationComponent
      include ApplicationHelper

      alias wiki_provider model

      options current_user: nil

      def title_with_provider_type_label
        helpers.safe_join([wiki_provider.name, " ", provider_type_label])
      end

      def user_connected?
        wiki_provider.user_connected?(current_user)
      end

      private

      def provider_type_label
        render(Primer::Beta::Text.new(tag: :span, font_weight: :light, color: :muted)) do
          "(%s)" % I18n.t("wikis.provider_types.#{wiki_provider}.name")
        end
      end
    end
  end
end

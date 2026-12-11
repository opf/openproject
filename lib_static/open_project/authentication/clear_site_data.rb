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
  module Authentication
    # Actively expire our local storage on the users device (e.g. on active logout or when a locked user is detected)
    # We cannot use all features of the header:
    # - "cache": This freezes Chrome until the cache is cleared, possibly for minutes in my testing
    # (https://crbug.com/40233601).
    #
    # - "cookies": The browser removes the cookies of the full main domain that we may have no control over.
    #
    # In a relative URL root, we would also clean related paths when clearing "storage", so we can't even do that there.
    module ClearSiteData
      module_function

      def response_headers
        return {} if OpenProject::Configuration.rails_relative_url_root.present?

        { "Clear-Site-Data" => '"storage"' }
      end
    end
  end
end

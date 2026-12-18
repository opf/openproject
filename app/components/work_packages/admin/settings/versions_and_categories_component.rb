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
  module Admin
    module Settings
      class VersionsAndCategoriesComponent < ApplicationComponent
        include OpTurbo::Streamable

        TARGET_VERSIONS_STATES = %i[action_required completed].freeze
        CATEGORIES_STATES = %i[planned action_required completed].freeze

        attr_reader :target_versions_state, :categories_state

        def self.combined_action_available?(target_versions_state:, categories_state:)
          target_versions_state == :action_required &&
            categories_state == :action_required &&
            Setting.work_package_multiple_versions_writable? &&
            Setting.work_package_multiple_categories_writable?
        end

        def initialize(target_versions_state:, categories_state:)
          raise ArgumentError, "Unknown target versions state: #{target_versions_state}" unless
            TARGET_VERSIONS_STATES.include?(target_versions_state)
          raise ArgumentError, "Unknown categories state: #{categories_state}" unless
            CATEGORIES_STATES.include?(categories_state)

          super()
          @target_versions_state = target_versions_state
          @categories_state = categories_state
        end

        private

        def merged?
          target_versions_state == :completed && categories_state == :completed
        end

        def combined_action?
          self.class.combined_action_available?(target_versions_state:, categories_state:)
        end

        def scoped_t(key, **)
          t(key, scope: "admin.settings.versions_and_categories", **)
        end

        def documentation_url
          OpenProject::Static::Links.url_for(:versions_and_categories_documentation)
        end
      end
    end
  end
end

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

module OpenProject::CustomStyles
  module ColorThemes
    module_function

    OpenProject::CustomStyles::ColorThemes::DEFAULT_THEME_NAME = "OpenProject (default)"

    PRIMER_PRIMARY_BUTTON_COLOR = "#1F883D"
    ACCENT_COLOR = "#0F41B5"
    DEFAULT_HEADER_BG_COLOR = "#0F41B5"

    THEMES = [
      {
        theme: OpenProject::CustomStyles::ColorThemes::DEFAULT_THEME_NAME,
        colors: {
          "primary-button-color" => PRIMER_PRIMARY_BUTTON_COLOR,
          "accent-color" => ACCENT_COLOR,
          "header-bg-color" => DEFAULT_HEADER_BG_COLOR,
          "main-menu-bg-color" => "#FFFFFF",
          "main-menu-bg-selected-background" => "#0F41B5"
        },
        logo: "logo_openproject_white_big.png",
        logo_dark: "logo_openproject_white_big.png",
        logo_light_high_contrast: "logo_openproject.png"
      },
      {
        theme: "OpenProject Gray",
        colors: {
          "primary-button-color" => PRIMER_PRIMARY_BUTTON_COLOR,
          "accent-color" => ACCENT_COLOR,
          "header-bg-color" => "#FAFAFA",
          "main-menu-bg-color" => "#ECECEC",
          "main-menu-bg-selected-background" => "#A9A9A9"
        },
        logo: "logo_openproject.png",
        logo_dark: "logo_openproject_white_big.png"
      },
      {
        theme: "OpenProject Navy Blue",
        colors: {
          "primary-button-color" => PRIMER_PRIMARY_BUTTON_COLOR,
          "accent-color" => ACCENT_COLOR,
          "header-bg-color" => "#05002C",
          "main-menu-bg-color" => "#0E2045",
          "main-menu-bg-selected-background" => "#3270DB"
        }
      }
    ].freeze

    def themes
      THEMES
    end
  end
end

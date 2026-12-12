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

    OpenProject::CustomStyles::ColorThemes::DEFAULT_THEME_NAME = "NorthTeam (default)"

    PRIMER_PRIMARY_BUTTON_COLOR = "#059669"
    ACCENT_COLOR = "#10B981"
    DEFAULT_HEADER_BG_COLOR = "#0B1F3A"

    THEMES = [
      {
        theme: OpenProject::CustomStyles::ColorThemes::DEFAULT_THEME_NAME,
        colors: {
          "primary-button-color" => PRIMER_PRIMARY_BUTTON_COLOR,
          "accent-color" => ACCENT_COLOR,
          "header-bg-color" => DEFAULT_HEADER_BG_COLOR,
          "main-menu-bg-color" => "#FFFFFF",
          "main-menu-bg-selected-background" => "#E7F7F1"
        },
        logo: "northteam-logo-white.svg",
        logo_dark: "northteam-logo-white.svg",
        logo_light_high_contrast: "northteam-logo.svg"
      },
      {
        theme: "NorthTeam Slate",
        colors: {
          "primary-button-color" => PRIMER_PRIMARY_BUTTON_COLOR,
          "accent-color" => ACCENT_COLOR,
          "header-bg-color" => "#F8FAFC",
          "main-menu-bg-color" => "#F1F5F9",
          "main-menu-bg-selected-background" => "#D1FAE5"
        },
        logo: "northteam-logo.svg",
        logo_dark: "northteam-logo-white.svg"
      },
      {
        theme: "NorthTeam Midnight",
        logo: "northteam-logo-white.svg",
        logo_dark: "northteam-logo-white.svg",
        colors: {
          "primary-button-color" => PRIMER_PRIMARY_BUTTON_COLOR,
          "accent-color" => ACCENT_COLOR,
          "header-bg-color" => "#0B1F3A",
          "main-menu-bg-color" => "#122A49",
          "main-menu-bg-selected-background" => "#0F5132"
        }
      }
    ].freeze

    def themes
      THEMES
    end
  end
end

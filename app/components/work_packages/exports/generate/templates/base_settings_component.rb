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
  module Exports
    module Generate
      module Templates
        class BaseSettingsComponent < ApplicationComponent
          include OpPrimer::ComponentHelpers
          include HyphenationOptions

          # Fields submitted as arrays; the rest are permitted as scalars.
          def self.array_fields = []

          attr_reader :settings, :disabled, :show_default_hint, :variant

          def initialize(settings: {}, disabled: false, show_default_hint: false, variant: nil)
            super()

            @settings = settings
            @disabled = disabled
            @show_default_hint = show_default_hint
            @variant = variant
          end

          def hyphenation_enabled
            boolean_setting(:hyphenation, false)
          end

          def hyphenation_language
            settings[:hyphenation_language].to_s
          end

          private

          def boolean_setting(key, default)
            return default unless settings.key?(key)

            ActiveModel::Type::Boolean.new.cast(settings[key])
          end
        end
      end
    end
  end
end

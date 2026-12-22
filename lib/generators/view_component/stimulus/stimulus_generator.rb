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

require "generators/view_component/abstract_generator"

module ViewComponent
  module Generators
    # Loaded instead of the gem's generator of the same name, as `lib` comes first
    # on the load path. The gem writes controllers next to the component, where
    # OpenProject's dynamic controller loader does not find them.
    class StimulusGenerator < ::Rails::Generators::NamedBase
      include ViewComponent::AbstractGenerator

      CONTROLLERS_PATH = "frontend/src/stimulus/controllers/dynamic"

      source_root File.expand_path("templates", __dir__)

      def create_stimulus_controller
        # `rails destroy` cannot tell whether the generator created this file or
        # whether it already belonged to another part of the application.
        return say_status(:keep, controller_path, :yellow) if behavior == :revoke

        template "component.controller.ts", controller_path
        warn_about_registered_identifier
      end

      private

      # The dynamic loader skips identifiers that are already registered.
      def warn_about_registered_identifier
        return unless Rails.root.join("frontend/src/stimulus/setup.ts").read.match?(/preregister\(\s*'#{identifier}'/)

        say_status(:warning, "#{identifier} is already registered in setup.ts, so this controller never loads. " \
                             "Rename the controller and its data-controller value.", :red)
      end

      def identifier
        [*class_path, file_name].join("--").dasherize
      end

      def controller_path
        File.join(CONTROLLERS_PATH, *class_path.map(&:dasherize), "#{file_name.dasherize}.controller.ts")
      end
    end
  end
end

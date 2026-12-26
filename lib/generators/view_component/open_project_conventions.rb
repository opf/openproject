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

module ViewComponent
  # Prepended to the gem's AbstractGenerator, so all methods are available in the
  # templates. They are private because Thor runs public methods as commands.
  module OpenProjectConventions
    private

    # The gem derives the identifier from the component's file name, including the
    # `_component` suffix, which does not match the path of our controllers.
    def stimulus_controller
      [*class_path, file_name].join("--").dasherize
    end

    def component_constants
      [*class_path, destination_file_name].map { |name| autoloaded_constant(name) }
    end

    # The component generator calls this before it writes any files.
    def class_collisions(*)
      super
      reject_registered_identifier if stimulus? && behavior == :invoke
    end

    # The dynamic loader skips identifiers that are already registered, so the
    # markup would connect to the existing controller instead of the new one.
    def reject_registered_identifier
      return unless Rails.root.join("frontend/src/stimulus/setup.ts").read.match?(/preregister\(\s*'#{stimulus_controller}'/)

      raise ::Rails::Generators::Error,
            "The Stimulus identifier '#{stimulus_controller}' is already registered in setup.ts. " \
            "Choose another name or generate the component without --stimulus."
    end

    # The gem checks this name for collisions with existing classes.
    def component_class_name
      component_constants.join("::")
    end

    def autoloaded_constant(name)
      Rails.autoloaders.main.inflector.camelize(name, destination_root)
    end

    def wrap_in_namespaces(code)
      namespaces = component_constants[..-2]
      paths = namespaces.each_index.map { |index| namespaces[..index].join("::") }

      paths.reverse.inject(code) do |body, path|
        keyword = path.safe_constantize.is_a?(Class) ? "class" : "module"
        "#{keyword} #{path.demodulize}\n#{body.indent(2)}end\n"
      end
    end
  end
end

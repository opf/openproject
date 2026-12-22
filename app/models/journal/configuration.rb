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

# Base class for thread-safe journal configuration flags.
# Subclasses define a configuration_name for logging purposes.
class Journal::Configuration
  class AbstractClassError < StandardError; end

  class << self
    def default_value = true

    def configuration_name
      raise AbstractClassError, "Journal::Configuration is abstract" if self == Journal::Configuration

      @configuration_name ||= "journal #{name.demodulize.underscore.humanize.downcase}"
    end

    # Allows controlling a journal-related setting within a block.
    # After the block is executed, the setting is returned to its original state.
    # In case the method is called multiple times within itself, the first setting prevails.
    def with(value, &)
      raise AbstractClassError, "Journal::Configuration is abstract" if self == Journal::Configuration

      if value.nil?
        yield
      elsif already_set?
        log_warning(value)
        yield
      else
        with_first(value, &)
      end
    end

    def value
      @value ||= Concurrent::ThreadLocalVar.new(default_value)
      @value.value
    end

    protected

    def with_first(new_value)
      old_value = value
      self.already_set = true
      self.value = new_value

      yield
    ensure
      self.value = old_value
      self.already_set = false
    end

    def log_warning(new_value)
      return if value == new_value

      Rails.logger.debug do
        "Ignoring setting #{configuration_name} to '#{new_value}' " \
          "as a parent block already set it to #{value}"
      end
    end

    def value=(new_value)
      @value.value = new_value
    end

    def already_set?
      @already_set ||= Concurrent::ThreadLocalVar.new(false)
      @already_set.value
    end

    def already_set=(value)
      @already_set.value = value
    end
  end
end

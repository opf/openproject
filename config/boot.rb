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

ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

# Load any local boot extras that is kept out of source control
# (e.g., silencing of deprecations)
if File.exist?(File.join(File.dirname(__FILE__), "additional_boot.rb"))
  instance_eval File.read(File.join(File.dirname(__FILE__), "additional_boot.rb"))
end

require "bundler/setup"

if %w[development test].include?(ENV["RAILS_ENV"] || ENV["RACK_ENV"] || "development")
  begin
    require "bootsnap/setup"
  rescue LoadError
  end
end

env = ENV.fetch("RAILS_ENV", nil)
# Disable deprecation warnings early on (before loading gems), which behaves as RUBYOPT="-w0"
# to disable the Ruby warnings in production.
# Set OPENPROJECT_PROD_DEPRECATIONS=true if you want to see them for debugging purposes
if env == "production" && ENV["OPENPROJECT_PROD_DEPRECATIONS"] != "true"
  require "structured_warnings"
  Warning[:deprecated] = false
  StructuredWarnings::BuiltInWarning.disable
  StructuredWarnings::DeprecationWarning.disable
end

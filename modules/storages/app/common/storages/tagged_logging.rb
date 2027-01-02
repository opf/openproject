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

module Storages
  module TaggedLogging
    delegate :info, :warn, :error, to: :logger

    # @param tag [Class, String, Array<Class, String>] the tag or list of tags to annotate the logs with
    # @yield [Logger]
    def with_tagged_logger(tag = self.class, &)
      logger.tagged(*tag, &)
    end

    # @param simple_error [SimpleError] an instance of SimpleError
    # @param context [Hash{Symbol => Object}] extra metadata that will be appended to the logs
    def log_adapter_error(simple_error, context = {})
      payload = simple_error.payload
      data =
        case payload
        in { status: Integer }
          { status: payload&.status, body: payload&.body.to_s }
        else
          payload.to_s
        end

      error_message = context.merge({ error_code: simple_error.code, data: })
      error error_message
    end

    # @param validation_result [Dry::Validation::Result]
    # @param context [Hash{Symbol, Object}]
    def log_validation_error(validation_result, context = {})
      error context.merge({ validation_message: validation_result.errors.to_h })
    end

    delegate :logger, to: :Rails
  end
end

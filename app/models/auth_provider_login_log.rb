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

class AuthProviderLoginLog < ApplicationRecord
  MESSAGE_LIMIT = 1000

  belongs_to :auth_provider

  scope :failed, -> { where(success: false) }
  scope :newest_first, -> { order(created_at: :desc) }

  def self.enabled?
    OpenProject::Configuration[:auth_provider_login_log_retention_seconds].to_i.positive?
  end

  def self.record(slug:, success:, error_type: nil, message: nil)
    return unless enabled?

    provider = AuthProvider.find_by(slug:)
    return if provider.nil?

    create!(
      auth_provider: provider,
      success:,
      error_type: error_type&.to_s&.truncate(255),
      message: message&.to_s&.truncate(MESSAGE_LIMIT)
    )
  rescue ActiveRecord::ActiveRecordError => e
    OpenProject.logger.error("Failed to record login for auth provider #{slug}", exception: e)
  end
end

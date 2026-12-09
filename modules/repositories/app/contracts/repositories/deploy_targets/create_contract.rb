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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module Repositories
  module DeployTargets
    class CreateContract < ::BaseContract
      include RequiresAdminGuard

      REPOSITORY_FORMAT = %r{\A[\w.-]+/[\w.-]+\z}

      attribute :provider
      attribute :name
      attribute :url
      attribute :repository
      attribute :api_key

      validates :provider, presence: true
      validates :name, presence: true, length: { maximum: 255 }
      validates :url, presence: true, length: { maximum: 255 }
      validates :url, url: true, if: -> { url.present? && errors.exclude?(:url) }
      validates :repository, presence: true, format: { with: REPOSITORY_FORMAT, allow_blank: true }
      validates :api_key, presence: true
      validate :provider_supports_deploy_targets, if: -> { provider.present? }
      validate :url_unique, if: -> { errors.exclude?(:url) }

      private

      def provider_supports_deploy_targets
        return if provider.supports_deploy_targets?

        errors.add(:provider, :invalid)
      end

      def url_unique
        return unless Repositories::DeployTarget.where.not(id: model.id)
                                                .exists?(provider_id: model.provider_id, repository:, url:)

        errors.add(:url, :taken)
      end
    end
  end
end

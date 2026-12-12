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
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module ITSM
  module MailServers
    class BaseContract < ::ModelContract
      HOSTNAME_REGEXP = /\A#{URI::RFC2396_REGEXP::PATTERN::HOSTNAME}\z/

      attribute :name
      attribute :protocol
      attribute :host
      attribute :port
      attribute :encryption

      validates :name, length: { maximum: 255 }
      validates :host, presence: true, length: { maximum: 255 }
      validates :port, numericality: { only_integer: true, in: 1..65_535 }

      validate :user_allowed_to_manage
      validate :host_is_fqdn_or_ip

      private

      def user_allowed_to_manage
        unless user.admin? && user.active?
          errors.add :base, :error_unauthorized
        end
      end

      def host_is_fqdn_or_ip
        return if host.blank?
        return if host.match?(HOSTNAME_REGEXP)
        return if host.match?(Resolv::IPv4::Regex)
        return if host.match?(Resolv::IPv6::Regex)

        errors.add :host, :invalid
      end
    end
  end
end

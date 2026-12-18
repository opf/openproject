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

module ITSM
  module OutgoingMailboxes
    class SetAttributesService < ::BaseServices::SetAttributes
      def set_attributes(params)
        normalize(params)
        super
      end

      def set_default_attributes(_params)
        smtp_server = MailServer.smtp.first

        if smtp_server.nil?
          model.errors.add(:mail_server, :blank)
        else
          model.mail_server = smtp_server
        end
      end

      private

      def normalize(params)
        params[:username] = params[:username].strip
        params[:sender_email] = EmailAddress::NORMALIZE.call(params[:sender_email])
      end
    end
  end
end

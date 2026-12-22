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
  module OutboundEmails
    class WorkPackageReplies
      class << self
        def of(work_package_id)
          RequestStore.fetch(key(work_package_id)) { new(work_package_id) }
        end

        def forget(work_package_id)
          RequestStore.delete(key(work_package_id))
        end

        private

        def key(work_package_id) = :"itsm_work_package_replies_#{work_package_id}"
      end

      def initialize(work_package_id)
        @work_package_id = work_package_id
      end

      def thread
        return @thread if defined?(@thread)

        @thread = EmailThread.find_by(work_package_id:)
      end

      def email_of(journal) = emails[journal.id]

      private

      attr_reader :work_package_id

      def emails
        @emails ||= thread ? thread.messages.replies.index_by(&:journal_id) : {}
      end
    end
  end
end

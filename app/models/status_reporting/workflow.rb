# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

module StatusReporting
  module Workflow
    DRAFT = "status_report_draft"
    READY = "status_report_ready"
    SENT = "status_report_sent"
    KEYS = [DRAFT, READY, SENT].freeze

    module_function

    def draft = Status.find_by(system_key: DRAFT)

    def ready = Status.find_by(system_key: READY)

    def sent = Status.find_by(system_key: SENT)

    def sent?(status) = key_for(status) == SENT

    def key_for(status)
      status&.system_key.presence_in(KEYS)
    end
  end
end

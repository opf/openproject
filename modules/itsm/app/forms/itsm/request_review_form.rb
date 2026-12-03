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
  class RequestReviewForm < ApplicationForm
    def initialize(allow_attachments:)
      super()
      @allow_attachments = allow_attachments
    end

    form do |f|
      f.hidden(name: :subject)
      f.hidden(name: :description)
      f.hidden(name: :location)

      if @allow_attachments
        limit = Setting.attachment_max_size.to_i.kilobytes
        f.file_field(name: :attachments,
                     label: I18n.t(:label_attachment_plural),
                     multiple: true,
                     max_size: limit,
                     file_too_large_message: I18n.t("itsm.service_portal.attachment_too_large",
                                                    limit: helpers.number_to_human_size(limit)))
      end
    end
  end
end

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

module WorkPackageTypes
  module NamedReferences
    class DefaultStatusForm < ApplicationForm
      # Not marked required: the browser would then refuse to submit a copy, which leaves it hidden.
      form do |status_form|
        status_form.select_list(name: :default_status_id,
                                label: I18n.t("workflows.form.default_status.label"),
                                caption: I18n.t("workflows.form.default_status.caption"),
                                include_blank: I18n.t(:actionview_instancetag_blank_option)) do |list|
          Status.where(is_readonly: false).to_a.each do |status|
            list.option(label: status.name, value: status.id)
          end
        end
      end
    end
  end
end

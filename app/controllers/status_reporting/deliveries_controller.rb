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

module StatusReporting
  class DeliveriesController < ApplicationController
    before_action :require_login
    authorization_checked! :show

    def show
      delivery = Delivery.archived.find_by(delivery_id: params.expect(:id))
      return head :not_found unless delivery

      work_package = WorkPackage.visible(current_user).find_by(id: delivery.work_package_id)
      return head :not_found unless work_package
      return render_403 unless current_user.allowed_in_work_package?(:export_work_packages, work_package)

      download(delivery)
    end

    private

    def download(delivery)
      no_store
      send_data delivery.snapshot,
                type: "application/json",
                filename: "status-report-#{delivery.work_package_id}-r#{delivery.revision}.json"
    end
  end
end

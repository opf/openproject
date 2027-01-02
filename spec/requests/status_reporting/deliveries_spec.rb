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

require "spec_helper"

RSpec.describe "Download sent status reports", type: :rails_request do
  let(:project) { create(:project, public: false, enabled_module_names: %w[work_package_tracking]) }
  let(:work_package) { create(:work_package, project:) }
  let(:user) { create(:user, member_with_permissions: { project => %i[view_work_packages export_work_packages] }) }
  let(:snapshot) { %({"format":"openreport","report":{"revision":3}}) }
  let(:delivery) do
    StatusReporting::Delivery.create!(
      work_package:, delivery_id: SecureRandom.uuid, snapshot:, destination_name: "Test instance",
      period_start: Date.new(2026, 12, 1), period_end: Date.new(2026, 12, 31), revision: 3,
      acknowledged_at: Time.current
    )
  end

  current_user { user }

  it "downloads the original JSON as an attachment after the module has been disabled", :aggregate_failures do
    expect(project).not_to be_module_enabled(:status_reporting)

    get status_reporting_delivery_path(delivery.delivery_id)

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/json")
    expect(response.headers["Content-Disposition"]).to include("attachment", "status-report-#{work_package.id}-r3.json")
    expect(response.body).to eq(snapshot)
  end

  context "without export permission" do
    let(:user) { create(:user, member_with_permissions: { project => [:view_work_packages] }) }

    it "rejects the download" do
      get status_reporting_delivery_path(delivery.delivery_id)

      expect(response).to have_http_status(:forbidden)
    end
  end

  context "without work package visibility" do
    let(:user) { create(:user) }

    it "does not disclose the snapshot" do
      get status_reporting_delivery_path(delivery.delivery_id)

      expect(response).to have_http_status(:not_found)
    end
  end

  it "does not expose pending deliveries" do
    delivery.update!(acknowledged_at: nil)

    get status_reporting_delivery_path(delivery.delivery_id)

    expect(response).to have_http_status(:not_found)
  end
end

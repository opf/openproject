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

RSpec.describe AuthProviderLoginLogs::CleanupJob, with_config: { auth_provider_login_log_retention_seconds: 2.hours.to_i } do
  let(:provider) { create(:oidc_provider) }

  def log_entry(ago)
    AuthProviderLoginLog.create!(auth_provider: provider, success: true, created_at: ago.ago)
  end

  it "deletes entries older than the retention period and keeps newer ones" do
    expired = log_entry(3.hours)
    recent = log_entry(1.hour)

    described_class.perform_now

    expect(AuthProviderLoginLog.all).to contain_exactly(recent)
    expect(AuthProviderLoginLog.exists?(expired.id)).to be(false)
  end

  it "deletes all entries when the login log is turned off",
     with_config: { auth_provider_login_log_retention_seconds: 0 } do
    log_entry(1.minute)

    described_class.perform_now

    expect(AuthProviderLoginLog.count).to eq 0
  end
end

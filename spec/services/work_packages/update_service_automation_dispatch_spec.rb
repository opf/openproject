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

RSpec.describe WorkPackages::UpdateService, "automation dispatch", type: :model do
  shared_let(:default_status) { create(:default_status) }
  shared_let(:closed_status) { create(:closed_status) }
  # The subject pattern re-derives when the status changes, so UpdateAncestorsService
  # re-saves the work package and replaces saved_changes after the status change.
  shared_let(:type) do
    create(:type, patterns: { subject: { blueprint: "\#{{id}} - {{status}}", enabled: true } })
  end
  shared_let(:project) { create(:project, types: [type]) }
  shared_let(:role) do
    create(:project_role, permissions: %i[view_work_packages edit_work_packages])
  end
  shared_let(:user) { create(:user, member_with_roles: { project => role }) }
  shared_let(:workflow) do
    create(:workflow, type:, role:, old_status: default_status, new_status: closed_status)
  end

  let!(:automation) { create(:automation, :with_status_changed_trigger) }
  let(:work_package) do
    create(:work_package, project:, type:, status: default_status, author: user)
  end

  before { login_as(user) }

  def update_work_package(**attributes)
    WorkPackages::UpdateService.new(user:, model: work_package).call(**attributes)
  end

  it "enqueues RunActionsJob when the status changes" do
    expect { update_work_package(status: closed_status) }
      .to have_enqueued_job(Automations::RunActionsJob)
  end

  it "enqueues with the status delta captured before the pattern re-save replaces saved_changes" do
    captured = nil
    allow(Automations::RunActionsJob).to receive(:perform_later) { |**kwargs| captured = kwargs }

    update_work_package(status: closed_status)

    expect(captured[:changes]).to include("status_id")
  end

  it "does not enqueue when a non-status attribute changes" do
    expect { update_work_package(description: "Changed description") }
      .not_to have_enqueued_job(Automations::RunActionsJob)
  end
end

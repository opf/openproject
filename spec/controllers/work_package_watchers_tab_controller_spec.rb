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

RSpec.describe WorkPackageWatchersTabController do
  shared_let(:user) { create(:admin) }
  shared_let(:project) { create(:project) }
  shared_let(:work_package) { create(:work_package, project:) }

  current_user { user }

  describe "GET /work_packages/:work_package_id/watchers_tab" do
    before do
      allow(WorkPackageWatchersTab::IndexComponent).to receive(:new).and_call_original
    end

    it "renders the watchers tab" do
      get("index", params: { work_package_id: work_package.id }, as: :turbo_stream)

      expect(WorkPackageWatchersTab::IndexComponent)
        .to have_received(:new).with(work_package:)

      expect(response).to be_successful
    end

    context "when the user is not authorized to view the work package" do
      current_user { create(:user) }

      it "responds with not found" do
        get("index", params: { work_package_id: work_package.id }, as: :turbo_stream)

        expect(response).to have_http_status(:not_found)
      end
    end
  end
end

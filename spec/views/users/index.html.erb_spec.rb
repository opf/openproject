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

RSpec.describe "users/index" do
  include EnterpriseTokenFactory

  shared_let(:admin) { create(:admin) }
  let!(:user) { create(:user, firstname: "Scarlet", lastname: "Scallywag") }

  before do
    User.system # create system user which is active but should not count towards limit

    assign(:query, UserQueries::Static.query(nil))

    without_partial_double_verification do
      allow(view).to receive_messages(current_user: admin, controller_name: "users", action_name: "index")
    end
  end

  describe "content header" do
    subject { view.content_for(:content_header).squish }

    context "with an Enterprise token" do
      before do
        create_enterprise_token("token_5_users", restrictions: { active_user_count: 5 })
      end

      it "shows the current number of active and allowed users" do
        render

        # expected active users: admin and user from above
        expect(subject).to have_text("2/5 booked active users")
      end
    end

    context "without an Enterprise token" do
      it "does not show the current number of active and allowed users" do
        render

        expect(subject).to have_no_text("booked active users")
      end
    end
  end
end

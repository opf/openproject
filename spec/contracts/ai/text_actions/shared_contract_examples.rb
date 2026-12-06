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

RSpec.shared_context "with text action contract users" do
  shared_let(:owner) { create(:user) }
  shared_let(:other_user) { create(:user) }
  shared_let(:admin) { create(:admin) }
end

RSpec.shared_examples "text action contract" do
  context "for an instance action" do
    let(:text_action) { instance_action }

    context "as an admin" do
      let(:current_user) { admin }

      it_behaves_like "contract is valid"
    end

    context "as a regular user" do
      let(:current_user) { owner }

      it_behaves_like "contract user is unauthorized"
    end

    context "as a locked admin" do
      let(:current_user) { create(:admin, status: Principal.statuses[:locked]) }

      it_behaves_like "contract user is unauthorized"
    end
  end

  context "for a personal action" do
    let(:text_action) { personal_action }

    context "as its owner" do
      let(:current_user) { owner }

      it_behaves_like "contract is valid"

      context "when user-defined actions are disallowed", with_settings: { ai_text_actions_user_defined: false } do
        it_behaves_like "contract user is unauthorized"
      end
    end

    context "as another user" do
      let(:current_user) { other_user }

      it_behaves_like "contract user is unauthorized"
    end

    context "as an admin who is not the owner" do
      let(:current_user) { admin }

      it_behaves_like "contract user is unauthorized"
    end
  end
end

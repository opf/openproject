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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"
require_module_spec_helper

RSpec.describe Documents::CopyContract, type: :model do
  shared_let(:role) { create(:project_role, permissions: [:manage_documents]) }
  shared_let(:user) { create(:user) }
  shared_let(:project) { create(:project) }

  # The contract validates the new (copy) document, not the source.
  let(:new_document) { build(:document, project:) }
  let(:contract) { described_class.new(new_document, user) }

  before do
    create(:member, user:, project:, roles: [role])
  end

  describe "validations" do
    it "is valid when the user has manage_documents permission in the destination project" do
      expect(contract).to be_valid
    end

    context "when the user lacks permission in the destination project" do
      let(:other_project) { create(:project) }
      let(:new_document) { build(:document, project: other_project) }

      it "is invalid" do
        expect(contract).not_to be_valid
        expect(contract.errors[:base]).to include(:error_unauthorized)
      end
    end
  end
end

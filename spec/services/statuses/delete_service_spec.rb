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

RSpec.describe Statuses::DeleteService do
  shared_let(:admin) { create(:admin) }

  subject(:service) { described_class.new(user: admin, model: status) }

  let(:status) { create(:status) }

  context "when nothing uses the status" do
    it "deletes it" do
      expect(service.call).to be_success
      expect(Status).not_to exist(status.id)
    end
  end

  context "when work packages use the status" do
    before { create(:work_package, status:) }

    it "refuses and says why" do
      result = service.call

      expect(result).to be_failure
      expect(result.errors.full_messages).to include("1 work package still uses it.")
      expect(Status).to exist(status.id)
    end
  end

  context "when the user is not an administrator" do
    subject(:service) { described_class.new(user: create(:user), model: status) }

    it "refuses" do
      expect(service.call).to be_failure
      expect(Status).to exist(status.id)
    end
  end
end

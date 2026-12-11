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

RSpec.describe Workflows::CreateService do
  shared_let(:admin) { create(:admin) }
  shared_let(:new_status) { create(:status, name: "New") }
  shared_let(:in_progress) { create(:status, name: "In progress") }
  shared_let(:source) { create(:named_workflow, name: "Standard flow", default_status: in_progress) }

  subject(:service) { described_class.new(user: admin) }

  describe "copying another workflow" do
    it "takes the source's default status" do
      result = service.call(name: "Copy", copy_from_id: source.id).result

      expect(result.default_status).to eq(in_progress)
    end

    it "takes the source's default status even when given a blank one" do
      result = service.call(name: "Copy", copy_from_id: source.id, default_status_id: nil).result

      expect(result.default_status).to eq(in_progress)
    end

    it "takes the default status it is given over the source's" do
      result = service.call(name: "Copy", copy_from_id: source.id, default_status_id: new_status.id).result

      expect(result.default_status).to eq(new_status)
    end
  end
end

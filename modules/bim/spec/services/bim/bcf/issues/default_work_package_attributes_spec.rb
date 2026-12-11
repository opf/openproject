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

RSpec.describe Bim::Bcf::Issues::DefaultWorkPackageAttributes do
  describe ".default_status" do
    subject(:default_status) { described_class.default_status(project, type: given_type) }

    shared_let(:global_default) { create(:default_status) }
    shared_let(:type) { create(:type) }
    shared_let(:project) { create(:project, types: [type]) }

    context "with a type" do
      let(:given_type) { type }
      let(:workflow_default) { create(:status) }

      before { type.default_variant.workflow.update!(default_status: workflow_default) }

      it "is the default status of the type's workflow in the project" do
        expect(default_status).to eq(workflow_default)
      end
    end

    context "without a type" do
      let(:given_type) { nil }

      it "is the global default status" do
        expect(default_status).to eq(global_default)
      end
    end
  end
end

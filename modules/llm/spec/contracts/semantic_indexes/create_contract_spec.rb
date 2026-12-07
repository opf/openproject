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
require_module_spec_helper
require "contracts/shared/model_contract_shared_context"

RSpec.describe SemanticIndexes::CreateContract do
  include_context "ModelContract shared context"
  include_context "with an embedding model offered"

  let(:semantic_index) { build(:semantic_index, :slot_assigned_by_system) }
  let(:contract) { described_class.new(semantic_index, current_user) }

  it_behaves_like "contract is valid for active admins and invalid for regular users"

  include_examples "contract reuses the model errors" do
    let(:current_user) { build_stubbed(:admin) }
  end

  context "with a chat model" do
    let(:current_user) { build_stubbed(:admin) }

    before { semantic_index.llm_model = provider.models.find_by!(external_id: "qwen3.6-27b") }

    it "is invalid" do
      expect(contract.validate).to be(false)
      expect(contract.errors.details[:llm_model_id]).to include(error: :not_offered)
    end
  end

  context "with automatic updates disabled" do
    let(:current_user) { build_stubbed(:admin) }

    before { semantic_index.automatic_updates = false }

    it "is valid and keeps the value" do
      expect(contract.validate).to be(true)
      expect(semantic_index.automatic_updates).to be(false)
    end
  end

  context "with a slot set by the user" do
    let(:current_user) { build_stubbed(:admin) }

    before { semantic_index.slot = 2 }

    it "is invalid" do
      expect(contract.validate).to be(false)
      expect(contract.errors.details[:slot]).to include(error: :error_readonly)
    end
  end
end

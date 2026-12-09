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

RSpec.describe SemanticIndexes::DeleteService do
  include_context "with an embedding model offered"

  let(:semantic_index) { create(:semantic_index) }
  let(:other_semantic_index) { create(:semantic_index) }
  let(:user) { build_stubbed(:admin) }

  subject(:result) { described_class.new(user:, model: semantic_index).call }

  def embeddings_of(semantic_index) = WorkPackageEmbedding.for_slot(semantic_index.slot).all

  before do
    create(:work_package_embedding, semantic_index:)
    create(:work_package_embedding, semantic_index: other_semantic_index)
  end

  it "deletes the semantic index with its embeddings" do
    expect(result).to be_success
    expect(SemanticIndex.all).to contain_exactly(other_semantic_index)
    expect(embeddings_of(semantic_index)).to be_empty
    expect(embeddings_of(other_semantic_index)).to exist
  end

  context "when the deletion is refused" do
    let(:semantic_index) { create(:semantic_index, :indexing) }

    it "keeps the embeddings" do
      expect(result).to be_failure
      expect(embeddings_of(semantic_index)).to exist
    end
  end
end

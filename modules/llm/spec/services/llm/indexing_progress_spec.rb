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

RSpec.describe Llm::IndexingProgress do
  subject(:progress) { described_class.new(semantic_index) }

  let(:semantic_index) { create(:semantic_index, :indexing) }

  def create_indexed(count = 1, **)
    create_list(:work_package_embedding, count, semantic_index:, **)
  end

  def create_failed(count = 1, **)
    create_list(:work_package_embedding, count, semantic_index:, embedding: nil, failed_at: Time.current, **)
  end

  describe "counts" do
    it "splits the work packages into indexed, failed and pending ones" do
      create_indexed
      create_failed
      create(:work_package_embedding, semantic_index:, work_package_updated_at: 1.day.ago)
      create(:work_package)

      expect(progress).to have_attributes(total_count: 4, indexed_count: 1, failed_count: 1, pending_count: 2)
    end

    it "counts a failed work package as failed although its text changed since" do
      create_failed(work_package_updated_at: 1.day.ago)

      expect(progress).to have_attributes(failed_count: 1, pending_count: 0)
    end

    it "ignores embeddings of other indexes" do
      create(:work_package_embedding)
      create(:work_package_embedding, embedding: nil, failed_at: Time.current)

      expect(progress).to have_attributes(total_count: 2, indexed_count: 0, failed_count: 0, pending_count: 2)
    end
  end

  describe "percentages" do
    it "reaches 100 percent done once all work packages are indexed or failed" do
      create_indexed
      create_failed(2)

      expect(progress).to have_attributes(indexed_percentage: 33, failed_percentage: 67, done_percentage: 100)
    end

    it "gives the rounding difference to the largest segment" do
      create_indexed
      create_failed(7)

      # 12.5% indexed, 87.5% failed
      expect(progress).to have_attributes(indexed_percentage: 12, failed_percentage: 88, done_percentage: 100)
    end

    it "gives the rounding difference to the first of equally large segments" do
      create_indexed
      create_failed
      create(:work_package)

      expect(progress).to have_attributes(indexed_percentage: 34, failed_percentage: 33)
    end

    it "shows every non-empty segment with at least one percent" do
      create_indexed
      create_failed
      allow(WorkPackage).to receive(:count).and_return(1000)

      expect(progress).to have_attributes(indexed_percentage: 1, failed_percentage: 1, done_percentage: 2)
    end

    it "is zero without work packages" do
      expect(progress).to have_attributes(indexed_percentage: 0, failed_percentage: 0, done_percentage: 0)
    end
  end
end

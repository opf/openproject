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

RSpec.describe CustomField::Hierarchy::HierarchyItemAdapter do
  let(:item) { build_stubbed(:hierarchy_item, label: "Foo") }
  let(:other_item) { build_stubbed(:hierarchy_item, label: "Bar") }

  subject(:adapter) { described_class.new(item:) }

  it "equals an adapter of the same item" do
    expect(adapter).to eq(described_class.new(item:))
  end

  it "does not equal an adapter of another item" do
    expect(adapter).not_to eq(described_class.new(item: other_item))
  end

  it "does not equal the item itself" do
    expect(adapter).not_to eq(item)
  end

  it "finds the value of an adapter of the same item as hash key" do
    groups = { [described_class.new(item:)] => 42 }

    expect(groups[[adapter]]).to eq(42)
  end
end

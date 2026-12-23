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

RSpec.describe CustomValue::HierarchyStrategy do
  let(:instance) { described_class.new(custom_value) }
  let(:custom_value) { CustomValue.new(custom_field:, value:) }
  let(:custom_field) { create(:list_wp_custom_field, possible_values: ["Foo Bar Baz"]) }
  let(:hierarchy_item) { custom_field.top_level_items.first }

  describe "#parse_value/#typed_value" do
    context "with a hierarchy item" do
      let(:value) { nil }

      it "returns the id and keeps the item for later retrieval" do
        expect(instance.parse_value(hierarchy_item)).to eql hierarchy_item.id.to_s

        expect(instance.typed_value).to eql hierarchy_item
      end
    end

    context "with an id string" do
      let(:value) { hierarchy_item.id.to_s }

      it "returns the string and finds the hierarchy item" do
        expect(instance.parse_value(value)).to eql value

        expect(instance.typed_value).to eql hierarchy_item
      end
    end

    context "with an id string of a missing item" do
      let(:value) { "0" }

      it "returns the string and finds no hierarchy item" do
        expect(instance.parse_value(value)).to eql value
        expect(instance.typed_value).to be_nil
      end
    end

    context "when value is blank" do
      let(:value) { "" }

      it "is nil" do
        expect(instance.parse_value(value)).to be_nil
        expect(instance.typed_value).to be_nil
      end
    end

    context "when value is nil" do
      let(:value) { nil }

      it "is nil" do
        expect(instance.parse_value(value)).to be_nil
        expect(instance.typed_value).to be_nil
      end
    end
  end

  describe "#formatted_value" do
    subject { instance.formatted_value }

    context "with an id string" do
      let(:value) { hierarchy_item.id.to_s }

      it "is the hierarchy item label" do
        expect(subject).to eql "Foo Bar Baz"
      end

      context "when item has short value" do
        before { hierarchy_item.update!(short: "foo") }

        it "is the hierarchy item label and short" do
          expect(subject).to eql "Foo Bar Baz (foo)"
        end
      end
    end

    context "with an id string of a missing item" do
      let(:value) { "0" }

      it "names the missing id" do
        expect(subject).to eql "0 not found"
      end
    end

    context "when value is blank" do
      let(:value) { "" }

      it { is_expected.to eql "" }
    end

    context "when value is nil" do
      let(:value) { nil }

      it { is_expected.to eql "" }
    end
  end

  describe "#validate_type_of_value" do
    subject { instance.validate_type_of_value }

    context "when value is an id of a missing item" do
      let(:value) { "0" }

      it { is_expected.to be :invalid }
    end

    context "when value is an id of an item of the custom field" do
      let(:value) { hierarchy_item.id.to_s }

      it { is_expected.to be_nil }
    end
  end

  context "with an id of an item of another custom field" do
    let(:other_custom_field) { create(:list_wp_custom_field, possible_values: ["Foreign"]) }
    let(:foreign_item) { other_custom_field.top_level_items.first }
    let(:value) { foreign_item.id.to_s }

    it "does not resolve the item" do
      expect(instance.typed_value).to be_nil
      expect(instance.formatted_value).to eq("#{foreign_item.id} not found")
    end

    it "rejects the value" do
      expect(instance.validate_type_of_value).to be :inclusion
    end

    it "still resolves the item for its own custom field in the same request" do
      instance.typed_value
      own_value = CustomValue.new(custom_field: other_custom_field, value:)

      expect(described_class.new(own_value).typed_value).to eq(foreign_item)
    end
  end
end

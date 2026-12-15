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

RSpec.describe JsonValidator do
  subject(:record) { model_class.new(data:) }

  let(:model_class) do
    Class.new do
      include ActiveModel::Model
      include ActiveModel::Attributes

      def self.name = "JsonValidatedRecord"

      attribute :data

      validates :data,
                json: {
                  schema: {
                    type: "object",
                    required: ["name"],
                    properties: { name: { type: "string" } }
                  }
                }
    end
  end

  context "with a hash matching the schema" do
    let(:data) { { "name" => "foo" } }

    it "is valid" do
      expect(record).to be_valid
    end
  end

  context "with a hash violating the schema" do
    let(:data) { { "name" => 1 } }

    it "is invalid" do
      expect(record).not_to be_valid
      expect(record.errors.where(:name, :type_mismatch)).to be_present
    end
  end

  context "with a JSON string" do
    let(:data) { '{"name": "foo"}' }

    it "decodes it" do
      expect(record.data).to eq("name" => "foo")
      expect(record.data_invalid_json).to be_nil
      expect(record).to be_valid
    end
  end

  context "with an invalid JSON string" do
    let(:data) { "{not json" }

    it "keeps the raw value and validates an empty object instead" do
      expect(record.data).to eq({})
      expect(record.data_invalid_json).to eq("{not json")
      expect(record).not_to be_valid
    end
  end
end

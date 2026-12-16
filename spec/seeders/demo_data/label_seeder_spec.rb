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

RSpec.describe DemoData::LabelSeeder do
  subject(:seeder) { described_class.new(seed_data) }

  shared_let(:admin) { create(:admin) }

  let(:seed_data) { Source::SeedData.new(data_hash) }
  let(:data_hash) do
    YAML.load <<~SEEDING_DATA_YAML
      labels:
      - name: Website
        reference: :label_website
    SEEDING_DATA_YAML
  end

  context "on a new instance without projects" do
    it "creates the label and references it in the seed data" do
      seeder.seed!

      expect(Label.pluck(:name)).to contain_exactly("Website")
      expect(seed_data.find_reference(:label_website)).to eq(Label.last)
    end
  end

  context "on an existing instance with projects already stored" do
    before { create(:project) }

    it "creates no labels" do
      seeder.seed!

      expect(Label.count).to eq 0
    end
  end
end

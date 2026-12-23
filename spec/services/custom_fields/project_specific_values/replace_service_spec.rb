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

RSpec.describe CustomFields::ProjectSpecificValues::ReplaceService, with_ee: %i[project_specific_list_values] do
  shared_let(:admin) { create(:admin) }
  shared_let(:project) { create(:project) }
  shared_let(:other_project) { create(:project) }

  let(:custom_field) { create(:list_wp_custom_field, mode, possible_values: %w[A B C]) }
  let(:option_a) { custom_field.custom_options.find_by!(value: "A") }
  let(:option_b) { custom_field.custom_options.find_by!(value: "B") }
  let(:option_c) { custom_field.custom_options.find_by!(value: "C") }

  subject(:service_call) do
    described_class.new(user: admin, model: custom_field).call(project:, value_ids: [option_a.id, option_b.id])
  end

  context "with an allowlist" do
    let(:mode) { :project_specific_allowlist }

    before do
      create(:project_specific_value_restriction, project:, custom_option: option_c)
      create(:project_specific_value_restriction, project: other_project, custom_option: option_c)
    end

    it "makes exactly the given options usable in the project only" do
      expect(service_call).to be_success

      expect(custom_field.usable_values_in(project)).to contain_exactly(option_a, option_b)
      expect(custom_field.usable_values_in(other_project)).to contain_exactly(option_c)
    end
  end

  context "with a blocklist" do
    let(:mode) { :project_specific_blocklist }

    it "blocks the other options in the project only" do
      expect(service_call).to be_success

      expect(custom_field.usable_values_in(project)).to contain_exactly(option_a, option_b)
      expect(custom_field.usable_values_in(other_project)).to contain_exactly(option_a, option_b, option_c)
    end
  end
end

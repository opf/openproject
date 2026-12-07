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

RSpec.describe Projects::Costs do
  subject(:project) { build(:project, logged_time_reduces_remaining_work:) }

  context "with a known mode" do
    let(:logged_time_reduces_remaining_work) { "ask" }

    it { is_expected.to be_valid }
  end

  context "with an unknown mode" do
    let(:logged_time_reduces_remaining_work) { "sometimes" }

    it "names the setting in the error message" do
      expect(project).not_to be_valid
      expect(project.errors.full_messages_for(:logged_time_reduces_remaining_work))
        .to contain_exactly("Logging time reduces remaining work is not set to one of the allowed values.")
    end
  end
end

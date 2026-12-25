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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe Planner::TypedReference do
  let(:work_package) { create(:work_package) }
  let(:user) { create(:user, member_with_permissions: { work_package.project => %i[view_work_packages] }) }
  let(:id) { work_package.id }

  subject(:reference) { described_class.new(text) }

  {
    "Ask Maya #%d" => "Ask Maya",
    "#%d Ask Maya" => "Ask Maya",
    "Ask Maya about ##%d today" => "Ask Maya about ##%d today",
    "#%d" => ""
  }.each do |typed, remaining|
    context "with #{typed.inspect}" do
      let(:text) { format(typed, id) }

      it "finds the work package and leaves #{remaining.inspect}" do
        expect(reference.work_package_for(user)).to eq(work_package)
        expect(reference.remaining_text).to eq(format(remaining, id))
      end
    end
  end

  context "without a reference" do
    let(:text) { "Learn C# and #hashtags" }

    it "finds nothing" do
      expect(reference.work_package_for(user)).to be_nil
    end
  end

  context "with a work package the user cannot see" do
    let(:text) { "Ask Maya ##{create(:work_package).id}" }

    it "finds nothing" do
      expect(reference.work_package_for(user)).to be_nil
    end
  end
end

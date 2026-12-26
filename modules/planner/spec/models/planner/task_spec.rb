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

RSpec.describe Planner::Task do
  let(:user) { build_stubbed(:user) }
  let(:subject_text) { "Reply to Lena" }
  let(:status) { build_stubbed(:status) }
  let(:work_package) { build_stubbed(:work_package, subject: subject_text, status:) }

  subject(:task) { described_class.new(work_package, user:) }

  it "offers no meeting" do
    expect(task.meeting_command).to be_nil
  end

  context "with a /meeting command" do
    let(:subject_text) { "Set up a /meeting about wiki permissions" }

    it "offers the meeting while open" do
      expect(task.meeting_command.title).to eq("Wiki permissions")
    end

    context "when closed" do
      let(:status) { build_stubbed(:closed_status) }

      it "offers no meeting" do
        expect(task.meeting_command).to be_nil
      end
    end
  end
end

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

RSpec.describe GroupMeetingsService, with_settings: { start_of_week: 1 } do
  let(:project) { create(:project) }
  let(:wednesday) { Time.zone.local(2025, 1, 29, 10) }
  let!(:today) { create(:meeting, project:, start_time: wednesday) }
  let!(:first) { create(:meeting, project:, start_time: wednesday + 1.week) }
  let!(:second) { create(:meeting, project:, start_time: first.start_time) }
  let(:scope) { Meeting.where(project:).includes(:project, :recurring_meeting) }

  around { |example| Timecop.freeze(wednesday) { example.run } }

  it "counts the later group once for display and keeps its records iterable" do
    service = described_class.new(scope, limit: 1)
    groups = nil
    queries = ActiveRecord::QueryRecorder.new { groups = service.call.result }

    expect(groups[:today]).to eq([today])
    expect(groups[:later].map(&:id)).to eq([first.id])
    expect(service.later_total).to eq(2)
    expect(queries.log.grep(/SELECT COUNT.*FROM "meetings"/i).size).to eq(1)
  end

  it "infers the total without a count when the later group fits exactly" do
    service = described_class.new(scope, limit: 2)
    queries = ActiveRecord::QueryRecorder.new { service.call }

    expect(service.later_total).to eq(2)
    expect(queries.log.grep(/SELECT COUNT.*FROM "meetings"/i)).to be_empty
  end

  it "returns all autocomplete options in group order without counting the meetings" do
    options = nil
    queries = ActiveRecord::QueryRecorder.new { options = described_class.new(scope, as_options: true, limit: 1).call.result }

    expect(queries.log.grep(/SELECT COUNT.*FROM "meetings"/i)).to be_empty
    expect(options.pluck(:id)).to eq([today.id, first.id, second.id])
    expect(options.pluck(:group_label)).to eq([I18n.t(:label_meeting_index_today),
                                               I18n.t(:label_meeting_index_later), I18n.t(:label_meeting_index_later)])
    expect(options.last).to include(name: second.title, project: project.name, frequency: nil)
  end
end

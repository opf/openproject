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

RSpec.describe MeetingAgendaItems::MoveToCurrentMeetingService, "concurrent changes", type: :model do
  include_context "with real database commits"

  let!(:project) { create(:project, enabled_module_names: %i[meetings]) }
  let!(:user) { create(:user, member_with_permissions: { project => %i[view_meetings manage_agendas] }) }
  let!(:meeting) { create(:meeting, project:) }
  let!(:backlog_item) { create(:meeting_agenda_item, meeting:, meeting_section: meeting.backlog) }

  let(:sections_locked) { Concurrent::Event.new }
  let(:release_move) { Concurrent::Event.new }
  let(:threads) { [] }

  after do
    release_move.set
    threads.each { it.join(5) }
    threads.select(&:alive?).each(&:kill)
  end

  def in_thread(&)
    result = Queue.new
    threads << Thread.new do
      ActiveRecord::Base.connection_pool.with_connection { result << yield }
    rescue StandardError => e
      result << e
    end
    result
  end

  def start_paused_move
    service = described_class.new(user:, meeting_agenda_item: backlog_item, meeting:)
    allow(service).to receive(:lock_sections).and_wrap_original do |original|
      original.call.tap do
        sections_locked.set
        raise "move was not released" unless release_move.wait(5)
      end
    end

    result = in_thread { service.call }
    raise "move did not lock the sections" unless sections_locked.wait(5)

    result
  end

  def wait_for_blocked_session
    Timeout.timeout(5) do
      sleep 0.01 until ActiveRecord::Base.connection.select_value(<<~SQL.squish).positive?
        SELECT count(*) FROM pg_stat_activity WHERE wait_event_type = 'Lock' AND datname = current_database()
      SQL
    end
  end

  def pop(result)
    Timeout.timeout(5) { result.pop }.tap { raise it if it.is_a?(Exception) }
  end

  it "lets a concurrent move into a meeting without sections wait for the default section", retry: 0 do
    other_item = create(:meeting_agenda_item, meeting:, meeting_section: meeting.backlog)
    first = start_paused_move
    second = in_thread { described_class.new(user:, meeting_agenda_item: other_item, meeting:).call }
    wait_for_blocked_session
    release_move.set

    expect(pop(first)).to be_success
    expect(pop(second)).to be_success
    expect(meeting.sections.reload.sole.agenda_items.map(&:id)).to eq([backlog_item.id, other_item.id])
  end

  it "keeps the default section the move is appending to when its last item is deleted", retry: 0 do
    default_section = create(:meeting_section, meeting:, title: "")
    last_item = create(:meeting_agenda_item, meeting:, meeting_section: default_section)
    move = start_paused_move

    deletion = in_thread { MeetingAgendaItem.find(last_item.id).destroy! }
    wait_for_blocked_session
    release_move.set

    expect(pop(move)).to be_success
    pop(deletion)
    expect(MeetingSection.where(id: default_section.id)).to exist
    expect(backlog_item.reload.meeting_section_id).to eq(default_section.id)
  end
end

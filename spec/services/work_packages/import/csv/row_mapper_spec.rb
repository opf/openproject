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

RSpec.describe WorkPackages::Import::CSV::RowMapper do
  subject(:mapper) { described_class.new(project:) }

  shared_let(:status) { create(:status, name: "New") }
  shared_let(:type) { create(:type, name: "Task", default_status: status) }
  shared_let(:other_type) { create(:type, name: "Bug", default_status: status) }
  shared_let(:project) { create(:project, types: [type, other_type]) }
  shared_let(:priority) { create(:issue_priority, name: "Normal") }
  shared_let(:category) { create(:category, project:, name: "Backend") }
  shared_let(:assignee) { create(:user, mail: "alice@example.com") }
  shared_let(:version) { create(:version, project:, name: "Sprint 12") }

  def row(values, number: 2, problems: [])
    WorkPackages::Import::CSV::Parser::Row.new(number:, values:, problems:)
  end

  def map(**values)
    mapper.call(row(values))
  end

  def map_row(values, **)
    mapper.call(row(values, **))
  end

  def unreadable_timestamp
    "must be a date and time written as YYYY-MM-DDTHH:MM:SSZ."
  end

  describe "attributes" do
    it "passes text through unchanged" do
      result = map(subject: "  Write the docs  ", description: "Line one")

      expect(result).to be_success
      expect(result.result.attributes).to eq(subject: "  Write the docs  ", description: "Line one")
    end

    it "skips blank cells rather than mapping them to nil" do
      result = map(subject: "Write the docs", description: "", type: nil)

      expect(result.result.attributes).to eq(subject: "Write the docs")
    end

    it "keeps created on, updated on and the author out of the attributes" do
      result = map(subject: "Write the docs",
                   created_at: "2026-01-04T09:00:00Z",
                   updated_at: "2026-01-05T10:30:00Z",
                   author: "alice@example.com")

      expect(result.result.attributes).to eq(subject: "Write the docs")
      expect(result.result.columns).to eq(created_at: Time.utc(2026, 1, 4, 9),
                                          updated_at: Time.utc(2026, 1, 5, 10, 30),
                                          author_id: assignee.id)
    end

    it "carries no author column where the cell is empty, so the importer stays the author" do
      result = map(subject: "Write the docs", author: "")

      expect(result.result.columns).to eq({})
    end
  end

  describe "lookups" do
    it "resolves type, status, priority and category by name, ignoring case and padding" do
      result = map(type: " task ", status: "NEW", priority: "normal", category: "backend")

      expect(result).to be_success
      expect(result.result.attributes).to eq(type:, status:, priority:, category:)
    end

    it "resolves the assignee by email, ignoring case" do
      result = map(assigned_to: "ALICE@example.com")

      expect(result.result.attributes).to eq(assigned_to: assignee)
    end

    it "resolves the accountable the same way the assignee is resolved" do
      result = map(responsible: "ALICE@example.com")

      expect(result.result.attributes).to eq(responsible: assignee)
    end

    it "hands the version over as the set of targets the work package holds" do
      result = map(version: "SPRINT 12")

      expect(result.result.attributes).to eq(target_version_ids: [version.id])
    end

    it "names the versions the project offers when one does not match" do
      result = map(version: "Sprint 99")

      expect(result).to be_failure
      expect(result.result.problems.first.message).to eq("does not exist in this project.")
      expect(mapper.available_values).to eq("version" => ["Sprint 12"])
    end

    # Beside the message rather than inside it, so the report can fold a long list away while
    # the download still carries all of it.
    it "collects the alternatives when a type is not in the project" do
      result = map(type: "Milestone")

      expect(result).to be_failure
      expect(result.result.problems.map(&:message)).to eq(["does not exist in this project."])
      expect(mapper.available_values).to eq("type" => ["Task", "Bug"])
    end

    it "reports a status without claiming it is project specific" do
      result = map(status: "Closed")

      expect(result.result.problems.first.message).to eq("does not exist.")
      expect(mapper.available_values).to eq("status" => ["New"])
    end

    # A list per attribute, not per failing cell: at the problem cap the difference is the bulk
    # of what the run stores.
    it "collects each list once, however many cells fail on it" do
      map_row({ type: "Milestone" }, number: 2)
      first = mapper.available_values["type"]

      2.times { |n| map_row({ type: "Milestone" }, number: n + 3) }

      expect(mapper.available_values.keys).to eq(["type"])
      expect(mapper.available_values["type"]).to equal(first)
    end

    it "collects nothing for an attribute no row failed on" do
      map(type: "Task")

      expect(mapper.available_values).to be_empty
    end

    it "hands every cell failing on the same attribute one shared message" do
      messages = Array.new(3) { |n| map_row({ type: "Milestone" }, number: n + 2).result.problems.first.message }

      expect(messages.map(&:object_id).uniq.size).to eq(1)
    end

    it "loads a lookup only when a row uses it" do
      allow(Status).to receive(:all).and_call_original

      map(type: "Task")

      expect(Status).not_to have_received(:all)
    end

    it "reports an unknown assignee without listing users" do
      result = map(assigned_to: "nobody@example.com")

      expect(result.result.problems.first.message)
        .to eq("does not match a user. Use the email address the user signs in with.")
    end

    it "resolves a user who has not signed in yet, and one who has been locked out" do
      invited = create(:user, mail: "invited@example.com", status: Principal.statuses[:invited])
      locked = create(:user, mail: "locked@example.com", status: Principal.statuses[:locked])

      expect(map(assigned_to: "invited@example.com").result.attributes).to eq(assigned_to: invited)
      expect(map(assigned_to: "locked@example.com").result.attributes).to eq(assigned_to: locked)
    end

    describe "resolving the users the rows name" do
      shared_let(:bob) { create(:user, mail: "bob@example.com") }

      let(:rows) do
        [row({ assigned_to: "ALICE@example.com" }),
         row({ assigned_to: " bob@example.com " }),
         row({ assigned_to: "alice@example.com", responsible: "bob@example.com" }),
         row({ assigned_to: "nobody@example.com" }),
         row({ responsible: "ALICE@example.com" }),
         row({ subject: "No assignee" })]
      end

      it "resolves every distinct address in one query" do
        allow(User).to receive(:not_builtin).and_call_original

        described_class.new(project:, rows:)

        expect(User).to have_received(:not_builtin).once
      end

      it "leaves nothing for the rows themselves to query" do
        mapper = described_class.new(project:, rows:)
        allow(User).to receive(:not_builtin).and_call_original

        rows.each { |row| mapper.call(row) }

        expect(User).not_to have_received(:not_builtin)
      end

      it "still reports an address it could not resolve" do
        result = described_class.new(project:, rows:).call(row({ assigned_to: "nobody@example.com" }))

        expect(result).to be_failure
        expect(result.result.problems.first)
          .to have_attributes(attribute: "assigned_to",
                              value: "nobody@example.com",
                              message: "does not match a user. " \
                                       "Use the email address the user signs in with.")
      end

      it "resolves the addresses it was built with" do
        mapper = described_class.new(project:, rows:)

        expect(mapper.call(rows.first).result.attributes).to eq(assigned_to: assignee)
        expect(mapper.call(rows.second).result.attributes).to eq(assigned_to: bob)
      end

      it "asks for nothing when no row names an assignee" do
        allow(User).to receive(:not_builtin).and_call_original

        described_class.new(project:, rows: [row({ subject: "No assignee" }), row({ assigned_to: "" })])

        expect(User).not_to have_received(:not_builtin)
      end
    end

    it "queries once for an email repeated across rows" do
      allow(User).to receive(:not_builtin).and_call_original

      3.times { mapper.call(row({ assigned_to: "alice@example.com" })) }

      expect(User).to have_received(:not_builtin).once
    end
  end

  describe "coercion" do
    it "reads dates as ISO 8601" do
      result = map(start_date: "2026-01-05", due_date: "2026-01-09")

      expect(result.result.attributes).to eq(start_date: Date.new(2026, 1, 5),
                                             due_date: Date.new(2026, 1, 9))
    end

    it "reads the date out of a cell a spreadsheet wrote with a time beside it" do
      result = map(start_date: "2026-01-05 00:00:00", due_date: "2026-01-09T12:30")

      expect(result.result.attributes).to eq(start_date: Date.new(2026, 1, 5),
                                             due_date: Date.new(2026, 1, 9))
    end

    it "reads a date written with slashes, the way a spreadsheet exports it" do
      expect(map(start_date: "2026/01/25").result.attributes).to eq(start_date: Date.new(2026, 1, 25))
    end

    it "rejects a date written in any other order, rather than guessing at which half is the month" do
      result = map(start_date: "01/05/2026")

      expect(result.result.problems.first.message).to eq("must be a date written as YYYY-MM-DD.")
    end

    it "leaves work to WorkPackage#estimated_hours=, which runs the same converter" do
      expect(map(estimated_hours: "1h30m").result.attributes).to eq(estimated_hours: "1h30m")
      expect(map(estimated_hours: "PT8H").result.attributes).to eq(estimated_hours: "PT8H")
    end

    it "leaves remaining work to WorkPackage#remaining_hours=, the same way" do
      expect(map(remaining_hours: "1h30m").result.attributes).to eq(remaining_hours: "1h30m")
      expect(map(remaining_hours: "4").result.attributes).to eq(remaining_hours: "4")
    end

    it "leaves a % complete it cannot read to the numericality validator" do
      expect(map(done_ratio: "half").result.attributes).to eq(done_ratio: "half")
    end

    it "passes a whole % complete through, sign or no sign" do
      expect(map(done_ratio: "50").result.attributes).to eq(done_ratio: "50")
      expect(map(done_ratio: "50%").result.attributes).to eq(done_ratio: "50%")
      expect(map(done_ratio: "99.0").result.attributes).to eq(done_ratio: "99.0")
    end

    it "rejects a fractional % complete, which the integer column would truncate in silence" do
      expect(map(done_ratio: "99.9").result.problems.first.message)
        .to eq("must be a whole number of percent, for example 50.")
      expect(map(done_ratio: "0.4")).to be_failure
    end

    it "rejects a Created on in the future" do
      result = map(created_at: 1.day.from_now.utc.iso8601)

      expect(result.result.problems.sole)
        .to have_attributes(attribute: "created_at", message: "must not be in the future.")
    end

    it "rejects an Updated on in the future" do
      result = map(updated_at: 1.day.from_now.utc.iso8601)

      expect(result.result.problems.sole).to have_attributes(attribute: "updated_at")
    end

    it "rejects a Created on later than the Updated on beside it" do
      result = map(created_at: "2024-05-06T11:15:00Z", updated_at: "2024-03-04T09:30:00Z")

      expect(result.result.problems.sole)
        .to have_attributes(attribute: "created_at",
                            value: "2024-05-06T11:15:00Z",
                            message: "must not be later than the value in Updated on.")
    end

    it "accepts a Created on equal to the Updated on beside it" do
      result = map(created_at: "2024-03-04T09:30:00Z", updated_at: "2024-03-04T09:30:00Z")

      expect(result).to be_success
    end

    it "says nothing about the order when one of the two could not be read" do
      result = map(created_at: "2024-05-06T11:15:00Z", updated_at: "last Tuesday")

      expect(result.result.problems.map(&:message)).to eq([unreadable_timestamp])
    end

    it "reads a timestamp whichever of its shapes the file writes" do
      expect(map(created_at: "2026-01-04 09:00").result.columns)
        .to eq(created_at: Time.utc(2026, 1, 4, 9))
      expect(map(created_at: "2026-01-04T09:00:30").result.columns)
        .to eq(created_at: Time.utc(2026, 1, 4, 9, 0, 30))
      expect(map(created_at: "2026-01-04").result.columns)
        .to eq(created_at: Time.utc(2026, 1, 4))
      expect(map(created_at: "2026/01/25 09:00 AM").result.columns)
        .to eq(created_at: Time.utc(2026, 1, 25, 9))
      expect(map(created_at: "2026-01-25 09:00 UTC").result.columns)
        .to eq(created_at: Time.utc(2026, 1, 25, 9))
    end

    it "rejects a timestamp it cannot read" do
      expect(map(created_at: "January the fourth").result.problems.first.message).to eq(unreadable_timestamp)
      expect(map(created_at: "2026-01-04 09:00 NOWHERE").result.problems.first.message).to eq(unreadable_timestamp)
    end
  end

  describe "problems" do
    it "carries the row number, the attribute caption and the value" do
      problem = map_row({ type: "Milestone" }, number: 7).result.problems.first

      expect(problem).to have_attributes(row: 7, attribute: "type", value: "Milestone")
    end

    it "collects every bad cell instead of stopping at the first" do
      result = map(type: "Milestone", status: "Closed", start_date: "yesterday")

      expect(result.result.problems.map(&:attribute)).to eq(%w[type status start_date])
    end

    it "keeps the problems the parser already found and leaves them unattributed" do
      result = map_row({ subject: "Write the docs" }, problems: ["has 4 cells but the header has 3."])

      expect(result).to be_failure
      expect(result.result.problems.first).to have_attributes(row: 2,
                                                              attribute: nil,
                                                              value: nil,
                                                              message: "has 4 cells but the header has 3.")
    end

    it "reports nothing the contract reports better" do
      expect(map(subject: "")).to be_success
    end
  end
end

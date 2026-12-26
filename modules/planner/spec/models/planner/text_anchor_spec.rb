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

RSpec.describe Planner::TextAnchor do
  let(:project) { create(:project) }
  let(:user) { create(:user, member_with_permissions: { project => %i[view_work_packages] }) }
  let(:work_package) { create(:work_package, project:, description: "The **launch date** is missing.") }
  let(:attributes) { { place: "description", quote: "launch date is", prefix: "The", suffix: "missing.", position: "3" } }
  let(:discussion) { Planner::Discussion.create!(user:, work_package:, title: "Ask Maya", text_anchor: anchor) }

  subject(:anchor) { described_class.for(work_package, attributes) }

  current_user { user }

  it "is stored with the discussion and goes away with it" do
    expect(discussion.text_anchor).to be_persisted
    expect { discussion.destroy }.to change(described_class, :count).by(-1)
  end

  it "is invalid without a quote, with an unknown place or with an overlong quote", :aggregate_failures do
    expect(described_class.for(work_package, attributes.merge(quote: ""))).not_to be_valid
    expect(described_class.for(work_package, attributes.merge(place: "title"))).not_to be_valid
    expect(described_class.for(work_package, attributes.merge(quote: "a" * 2001))).not_to be_valid
  end

  describe "#changed_since?" do
    subject(:changed) do
      discussion
      work_package.update_column(:description, description)
      described_class.last.changed_since?
    end

    context "with the same text" do
      let(:description) { "The **launch date** is missing." }

      it { is_expected.to be(false) }
    end

    context "when only the formatting or other parts changed" do
      let(:description) { "Please note:\n\nThe launch _date_ is missing." }

      it { is_expected.to be(false) }
    end

    context "when the passage changed" do
      let(:description) { "The launch date was missing." }

      it { is_expected.to be(true) }
    end

    context "when the text is gone" do
      let(:description) { nil }

      it { is_expected.to be(true) }
    end
  end

  describe "in a comment" do
    let(:journal) do
      work_package.add_journal(user:, notes: "Ask Maya")
      work_package.save!
      work_package.journals.last
    end
    let(:attributes) { { place: "comment", journal_id: journal.id, quote: "Maya", position: 3 } }

    it "belongs to that comment" do
      expect(anchor).to be_valid
      expect(anchor.journal).to eq(journal)
    end

    it "is invalid for an internal comment the user cannot see" do
      journal.update_column(:internal, true)

      expect(anchor).not_to be_valid
    end

    it "is invalid for a comment of another work package" do
      attributes[:journal_id] = create(:work_package).journals.last.id

      expect(anchor).not_to be_valid
    end
  end
end

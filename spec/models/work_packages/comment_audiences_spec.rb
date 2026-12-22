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

RSpec.describe WorkPackages::CommentAudiences do
  let(:project) { build_stubbed(:project) }
  let(:work_package) { build_stubbed(:work_package, project:) }
  let(:user) { build_stubbed(:user) }
  let(:journal) { build_stubbed(:work_package_journal) }
  let(:letter) do
    instance_double(WorkPackages::CommentAudience,
                    key: "letter",
                    available?: true,
                    delivery:,
                    delivery_changed_journal_ids: [1, 2],
                    redeliverable?: redeliverable)
  end
  let(:redeliverable) { true }
  let(:delivery) { WorkPackages::CommentDelivery.new(state: :delivered, label: "Sent by letter", icon: :mail) }

  before do
    allow(described_class).to receive(:registry).and_return(
      [WorkPackages::CommentAudiences::Regular.new, WorkPackages::CommentAudiences::Internal.new].index_by(&:key)
    )

    described_class.register(letter)
  end

  describe ".register" do
    it "rejects a key that is already registered, including a built-in one" do
      expect { described_class.register(instance_double(WorkPackages::CommentAudience, key: :internal)) }
        .to raise_error(ArgumentError, /internal/)
      expect(described_class.find("internal")).to be_a(WorkPackages::CommentAudiences::Internal)
    end
  end

  describe ".find" do
    it "finds built-in and registered audiences by their key" do
      expect(described_class.find("regular")).to be_a(WorkPackages::CommentAudiences::Regular)
      expect(described_class.find(:letter)).to eq(letter)
    end

    it "finds nothing for an unknown or missing key" do
      expect(described_class.find("pigeon")).to be_nil
      expect(described_class.find(nil)).to be_nil
    end
  end

  describe ".resolve" do
    it "is the regular comment when no audience is asked for" do
      expect(described_class.resolve(nil)).to be_a(WorkPackages::CommentAudiences::Regular)
      expect(described_class.resolve("")).to be_a(WorkPackages::CommentAudiences::Regular)
    end

    it "finds the audience asked for" do
      expect(described_class.resolve("letter")).to eq(letter)
    end

    it "finds nothing for an unknown key instead of falling back" do
      expect(described_class.resolve("Internal")).to be_nil
    end
  end

  describe ".default" do
    it "is the regular comment" do
      expect(described_class.default).to be_a(WorkPackages::CommentAudiences::Regular)
    end
  end

  describe ".available_for" do
    before do
      allow(project).to receive(:internal_comments_enabled?).and_return(internal_comments_enabled)
      allow(user).to receive(:allowed_in_project?).with(:add_internal_comments, project).and_return(true)
    end

    let(:internal_comments_enabled) { true }

    it "lists the audiences available for the work package and the user, in order" do
      expect(described_class.available_for(work_package:, user:).map(&:key)).to eq(%w[regular internal letter])
      expect(letter).to have_received(:available?).with(work_package:, user:)
    end

    context "when internal comments are disabled in the project" do
      let(:internal_comments_enabled) { false }

      it "leaves out internal comments" do
        expect(described_class.available_for(work_package:, user:).map(&:key)).to eq(%w[regular letter])
      end
    end
  end

  describe ".of" do
    it "is the regular comment by default" do
      expect(described_class.of(journal)).to be_a(WorkPackages::CommentAudiences::Regular)
    end

    context "with a comment posted to a registered audience" do
      let(:reply) { instance_double(WorkPackages::CommentAudience, key: "email_reply") }
      let(:journal) { build_stubbed(:work_package_journal, audience: :email_reply) }

      before { described_class.register(reply) }

      it "returns that audience" do
        expect(described_class.of(journal)).to eq(reply)
      end
    end

    context "with a comment posted to an audience that is not registered" do
      let(:journal) { build_stubbed(:work_package_journal, audience: :email_reply) }

      it "is the regular comment" do
        expect(described_class.of(journal)).to be_a(WorkPackages::CommentAudiences::Regular)
      end
    end

    context "with an internal comment" do
      let(:journal) { build_stubbed(:work_package_journal, audience: :internal) }

      it "returns the internal audience" do
        expect(described_class.of(journal)).to be_a(WorkPackages::CommentAudiences::Internal)
      end
    end

    context "with a journal of something other than a work package" do
      let(:journal) { build_stubbed(:project_journal) }

      it "refuses it" do
        expect { described_class.of(journal) }.to raise_error(ArgumentError, /Project journals/)
      end
    end
  end

  describe ".delivery" do
    it "returns nothing for a regular comment" do
      expect(described_class.delivery(journal)).to be_nil
    end

    context "with a comment for an audience that delivers it" do
      before { allow(described_class).to receive(:of).with(journal).and_return(letter) }

      it "returns how the comment was delivered to its audience" do
        expect(described_class.delivery(journal)).to eq(delivery)
      end
    end
  end

  describe ".recorded_delivery" do
    let(:audience) { "letter" }
    let(:cause) { Journal::CausedByCommentDelivery.new(audience:, journal_id: 1, status: "sent") }

    before { allow(letter).to receive(:recorded_delivery).with(cause).and_return(delivery) }

    it "asks the audience of the entry" do
      expect(described_class.recorded_delivery(cause)).to eq(delivery)
    end

    context "when the audience is gone" do
      let(:audience) { "pigeon" }

      it "is nothing" do
        expect(described_class.recorded_delivery(cause)).to be_nil
      end
    end
  end

  describe ".redeliverable" do
    before { allow(described_class).to receive(:of).with(journal).and_return(letter) }

    it "returns the audience that can send the comment again for the user" do
      expect(described_class.redeliverable(journal, user:)).to eq(letter)
      expect(letter).to have_received(:redeliverable?).with(journal, user:)
    end

    context "when no audience can send it again" do
      let(:redeliverable) { false }

      it "returns nothing" do
        expect(described_class.redeliverable(journal, user:)).to be_nil
      end
    end
  end

  describe ".delivery_changed_journal_ids" do
    it "collects the comments of all audiences whose delivery changed" do
      expect(described_class.delivery_changed_journal_ids(work_package:, since: 1.minute.ago)).to eq([1, 2])
    end
  end
end

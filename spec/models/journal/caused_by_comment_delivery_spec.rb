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

RSpec.describe Journal::CausedByCommentDelivery do
  describe ".from" do
    subject(:cause) { described_class.from(stored) }

    let(:stored) do
      {
        "type" => "comment_delivery",
        "audience" => "letter",
        "journal_id" => 42,
        "status" => "failed",
        "error_code" => "unreachable"
      }
    end

    it "reads what it stored" do
      expect(cause).to have_attributes(audience: "letter", journal_id: 42, status: "failed", error_code: "unreachable")
      expect(cause.to_hash).to eq(stored)
    end

    context "without an error" do
      let(:stored) { described_class.new(audience: "letter", journal_id: 42, status: "sent").to_hash }

      it "has no error code" do
        expect(cause).to have_attributes(status: "sent", error_code: nil)
      end
    end

    context "with another cause" do
      let(:stored) { { "type" => "email" } }

      it { is_expected.to be_nil }
    end

    context "without a cause" do
      let(:stored) { {} }

      it { is_expected.to be_nil }
    end
  end
end

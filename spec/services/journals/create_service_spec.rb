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

RSpec.describe Journals::CreateService do
  let(:work_package) { build_stubbed(:work_package) }
  let(:user) { build_stubbed(:user) }

  describe "#call" do
    it "rejects a cause that is not a cause object" do
      expect { described_class.new(work_package, user).call(cause: { "type" => "default_attribute_written" }) }
        .to raise_error(CauseOfChange::InvalidCauseError, /got Hash/)
    end

    context "with an audience", with_settings: { journal_aggregation_time_minutes: 5 } do
      let(:user) { create(:admin) }
      let(:work_package) { create(:work_package, author: user) }
      let(:service) { described_class.new(work_package, user) }
      let!(:previous) do
        work_package.update_column(:subject, "Changed")
        service.call.result
      end

      it "writes a regular comment by default" do
        expect(service.call(notes: "Hello").result.audience).to eq("regular")
      end

      it "writes a regular comment when the audience is explicitly nil" do
        expect(service.call(notes: "Hello", audience: nil).result.audience).to eq("regular")
      end

      it "writes a regular comment when the audience is blank" do
        expect(service.call(notes: "Hello", audience: "").result.audience).to eq("regular")
      end

      it "writes the comment for the audience" do
        expect(service.call(notes: "Hello", audience: "email_reply").result.audience).to eq("email_reply")
      end

      it "keeps a comment for another audience apart from the previous journal" do
        expect(service.call(notes: "Hello", audience: "email_reply").result.id).not_to eq(previous.id)
      end

      it "aggregates a comment for the same audience into the previous journal" do
        expect(service.call(notes: "Hello").result.id).to eq(previous.id)
      end
    end
  end
end

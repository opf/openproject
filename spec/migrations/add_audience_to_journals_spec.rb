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
require Rails.root.join("db/migrate/20261216140541_add_audience_to_journals.rb")

RSpec.describe AddAudienceToJournals, type: :model do
  let(:work_package) { create(:work_package) }
  let!(:regular_comment) { create(:work_package_journal, journable: work_package, version: 2) }
  let!(:internal_comment) { create(:work_package_journal, journable: work_package, version: 3, audience: :internal) }
  let!(:reply) { create(:work_package_journal, journable: work_package, version: 4, audience: :email_reply) }

  let(:values_of) do
    ->(column) { Journal.where(id: [regular_comment, internal_comment, reply]).pluck(:id, Arel.sql(column)).to_h }
  end

  before { ActiveRecord::Migration.suppress_messages { described_class.migrate(:down) } }

  it "keeps only the internal comments restricted when rolled back" do
    expect(values_of.("restricted")).to eq(regular_comment.id => false, internal_comment.id => true, reply.id => false)
  end

  it "makes restricted comments internal and all others regular" do
    ActiveRecord::Migration.suppress_messages { described_class.migrate(:up) }

    expect(values_of.("audience"))
      .to eq(regular_comment.id => "regular", internal_comment.id => "internal", reply.id => "regular")
  end
end

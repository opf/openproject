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
require Rails.root.join("db/migrate/20261211090000_require_status_readonly_flag.rb")

RSpec.describe RequireStatusReadonlyFlag, type: :model do
  subject(:migrate) do
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
  end

  shared_let(:status) { create(:status) }

  before do
    ActiveRecord::Migration.suppress_messages { described_class.new.down }
    status.update_column(:is_readonly, nil)
  end

  def stored_flag = Status.where(id: status.id).pick(:is_readonly)

  it "turns an unset read-only flag into false" do
    expect { migrate }.to change { stored_flag }.from(nil).to(false)
  end

  it "requires the read-only flag from then on" do
    migrate

    expect { status.update_column(:is_readonly, nil) }.to raise_error(ActiveRecord::NotNullViolation)
  end
end

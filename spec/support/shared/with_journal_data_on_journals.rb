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

require Rails.root.join("db/migrate/20261217150000_move_journal_periods_to_data_tables.rb")

# For specs of migrations written against journals that still had data_id, data_type and
# validity_period. Create the records with the current factories first, then call
# `move_journal_data_back_to_journals`. The example's transaction rolls the schema change back.
RSpec.shared_context "with journal data on journals" do
  def move_journal_data_back_to_journals
    ActiveRecord::Migration.suppress_messages { MoveJournalPeriodsToDataTables.new.down }
    reset_journal_column_information
  end

  def reset_journal_column_information
    Journal.reset_column_information
    MoveJournalPeriodsToDataTables::DATA_TABLES.each_key { it.constantize.reset_column_information }
  end

  after { reset_journal_column_information }
end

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
require Rails.root.join("modules/planner/db/migrate/20261225230000_replace_planner_day_parts_with_placements.rb")
require Rails.root.join("modules/planner/db/migrate/20261226080000_add_deferred_until_to_planner_placements.rb")

RSpec.describe ReplacePlannerDayPartsWithPlacements, type: :model do
  let!(:status) { create(:default_status) }
  let!(:priority) { create(:default_priority) }
  let(:project) { Planner::ProjectService.new(create(:user)).call.result }
  let(:today) { ActiveRecord::Base.connection.select_value("SELECT CURRENT_DATE") }
  let!(:field) { create(:list_wp_custom_field, name: "Day part") }
  let!(:other_field) { create(:list_wp_custom_field, name: "Team") }

  def create_todo(subject, date)
    create(:work_package, project:, type: project.enabled_types.first, subject:, start_date: date, due_date: date)
  end

  def subjects_in(bucket) = Planner::Placement.where(bucket:).order(:position).map { it.task.subject }

  before do
    create_todo("undated", nil)
    create_todo("tomorrow", today + 1)
    create_todo("left over", today - 1)
    todo = create_todo("today", today)
    create(:work_package, due_date: today)

    [field, other_field].each do |custom_field|
      create(:custom_value, custom_field:, customized: todo, value: custom_field.custom_options.first.id)
    end
    field.update_column(:semantic_key, "day_part")

    ActiveRecord::Migration.suppress_messages do
      described_class.new.down
      described_class.new.up
      AddDeferredUntilToPlannerPlacements.migrate(:up)
    end
    Planner::Placement.reset_column_information
  end

  it "puts today's to-dos next and all others in the backlog, by date" do
    expect(subjects_in("next")).to eq(["today"])
    expect(subjects_in("backlog")).to eq(["left over", "tomorrow", "undated"])
  end

  it "deletes the day part field with its values" do
    expect(CustomField.pluck(:id)).to eq([other_field.id])
    expect(CustomValue.distinct.pluck(:custom_field_id)).to eq([other_field.id])
    expect(CustomOption.distinct.pluck(:custom_field_id)).to eq([other_field.id])
  end
end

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
require Rails.root.join("modules/planner/db/migrate/20261225120000_limit_planner_task_links_to_one_work_package.rb")

RSpec.describe LimitPlannerTaskLinksToOneWorkPackage, type: :model do
  let(:user) { create(:user) }
  let(:first) { create(:work_package, subject: "Launch plan") }
  let(:second) { create(:work_package) }

  before { ActiveRecord::Migration.suppress_messages { described_class.migrate(:down) } }

  def linked_task(subject, *work_packages)
    create(:work_package, subject:).tap do |task|
      work_packages.each { Planner::TaskLink.new(user:, task:, work_package: it).save!(validate: false) }
    end
  end

  it "keeps the first link of a to-do and takes its number out of the title", :aggregate_failures do
    only_a_number = linked_task("##{first.id}", first)
    at_the_end = linked_task("Ask Maya ##{first.id}", first)
    in_a_sentence = linked_task("Compare ##{first.id} and ##{second.id} today", first, second)

    ActiveRecord::Migration.suppress_messages { described_class.migrate(:up) }

    expect(only_a_number.reload.subject).to eq("Launch plan")
    expect(at_the_end.reload.subject).to eq("Ask Maya")
    expect(in_a_sentence.reload.subject).to eq("Compare ##{first.id} and ##{second.id} today")
    expect(Planner::TaskLink.where(task: in_a_sentence).pluck(:work_package_id)).to eq([first.id])
  end
end

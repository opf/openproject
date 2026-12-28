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
require Rails.root.join("db/migrate/20261205100000_add_result_mode_to_ai_text_actions.rb")

RSpec.describe AddResultModeToAITextActions, type: :model do
  let(:migration) { described_class.new }

  let!(:suggest_subject) do
    create(:ai_text_action, label: "Betreff vorschlagen",
                            prompt: "You write a subject line for a work package, based on the text you receive.")
  end
  let!(:rewritten_prompt) do
    create(:ai_text_action, label: "Suggest subject",
                            prompt: "Write a subject line. You write a subject line for a work package.")
  end
  let!(:proofread) { create(:ai_text_action, label: "Proofread", prompt: "You fix the spelling.") }

  before do
    ActiveRecord::Migration.suppress_messages { migration.migrate(:down) }
    AI::TextAction.reset_column_information
  end

  subject(:migrate) do
    ActiveRecord::Migration.suppress_messages { migration.migrate(:up) }
    AI::TextAction.reset_column_information
  end

  it "makes the seeded Suggest subject action copy only and defaults everything else to replace" do
    migrate

    expect(AI::TextAction.columns_hash["result_mode"]).to have_attributes(null: false, default: "replace")
    expect(suggest_subject.reload).to be_result_mode_copy
    expect(rewritten_prompt.reload).to be_result_mode_replace
    expect(proofread.reload).to be_result_mode_replace
  end
end

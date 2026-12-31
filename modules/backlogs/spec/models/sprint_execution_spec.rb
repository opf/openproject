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

require "rails_helper"

RSpec.describe SprintExecution do
  let(:project) { create(:project) }
  let(:sprint) { create(:sprint, project:) }
  let(:started_at) { 2.days.ago }
  let(:completed_at) { nil }

  subject(:execution) { described_class.new(sprint:, project:, started_at:, completed_at:) }

  describe "associations" do
    it { is_expected.to belong_to(:sprint).inverse_of(:executions) }
    it { is_expected.to belong_to(:project) }
  end

  describe "validations" do
    it "is valid when started" do
      expect(execution).to be_valid
    end

    it "is invalid without started_at" do
      execution.started_at = nil

      expect(execution).not_to be_valid
      expect(execution.errors).to be_added(:started_at, :blank)
    end

    context "when completed after it was started" do
      let(:completed_at) { 1.day.ago }

      it { is_expected.to be_valid }
    end

    context "when completed before it was started" do
      let(:completed_at) { 3.days.ago }

      it "is invalid" do
        expect(execution).not_to be_valid
        expect(execution.errors.details[:completed_at]).to include(a_hash_including(error: :greater_than_or_equal_to))
      end
    end

    it "validates uniqueness of project_id scoped to sprint_id" do
      execution.save!

      expect(execution).to validate_uniqueness_of(:project_id).scoped_to(:sprint_id)
    end
  end

  describe "database constraints" do
    it "rejects a second execution for the same sprint and project" do
      execution.save!
      duplicate = described_class.new(sprint:, project:, started_at:)

      expect { duplicate.save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "is deleted along with its sprint" do
      execution.save!

      expect { sprint.destroy! }.to change(described_class, :count).by(-1)
    end
  end
end

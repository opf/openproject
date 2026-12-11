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

RSpec.describe Queries::Sprints::Filters::StatusFilter do
  it_behaves_like "basic query filter" do
    let(:class_key) { :status }
    let(:human_name) { Sprint.human_attribute_name(:status) }
    let(:type) { :list }
    let(:model) { Sprint }

    describe "#allowed_values" do
      it "lists all statuses" do
        expect(instance.allowed_values.map(&:last)).to contain_exactly("in_planning", "active", "completed")
      end
    end
  end

  describe "#apply_to" do
    shared_let(:in_planning) { create(:sprint, :in_planning) }
    shared_let(:active) { create(:sprint, :active) }
    shared_let(:completed) { create(:sprint, :completed) }

    let(:scope) { Sprint.all }

    subject(:filtered) do
      described_class.create!(operator:, values:).apply_to(scope)
    end

    context "with = operator" do
      let(:operator) { "=" }

      context "with single status" do
        let(:values) { %w[active] }

        it "selects sprints with that status" do
          expect(filtered).to contain_exactly(active)
        end
      end

      context "with several statuses" do
        let(:values) { %w[in_planning completed] }

        it "selects sprints with those statuses" do
          expect(filtered).to contain_exactly(in_planning, completed)
        end
      end

      context "with none value" do
        let(:values) { %w[-1] }

        it "selects no sprints" do
          expect(filtered).to be_empty
        end
      end

      context "with none value next to status" do
        let(:values) { %w[-1 active] }

        it "selects sprints with that status" do
          expect(filtered).to contain_exactly(active)
        end
      end

      context "with not a status value" do
        let(:values) { %w[destroy_all] }

        it "matches no sprints and breaks nothing" do
          expect(filtered).to be_empty
          expect(Sprint.count).to eq(3)
        end
      end

      context "when scope already has conditions" do
        let(:values) { %w[completed] }
        let(:scope) { Sprint.excluding(in_planning) }

        it "selects from that scope" do
          expect(filtered).to contain_exactly(completed)
        end
      end
    end

    context "with ! operator" do
      let(:operator) { "!" }

      context "with single status" do
        let(:values) { %w[active] }

        it "rejects sprints with that status" do
          expect(filtered).to contain_exactly(in_planning, completed)
        end
      end

      context "with several statuses" do
        let(:values) { %w[in_planning completed] }

        it "rejects sprints with those statuses" do
          expect(filtered).to contain_exactly(active)
        end
      end

      context "with none value" do
        let(:values) { %w[-1] }

        it "rejects no sprints" do
          expect(filtered).to contain_exactly(in_planning, active, completed)
        end
      end

      context "with none value next to status" do
        let(:values) { %w[-1 active] }

        it "rejects sprints with that status" do
          expect(filtered).to contain_exactly(in_planning, completed)
        end
      end

      context "with not a status value" do
        let(:values) { %w[destroy_all] }

        it "matches all sprints and breaks nothing" do
          expect(filtered).to contain_exactly(in_planning, active, completed)
          expect(Sprint.count).to eq(3)
        end
      end

      context "when scope already has conditions" do
        let(:values) { %w[completed] }
        let(:scope) { Sprint.excluding(in_planning) }

        it "rejects from that scope" do
          expect(filtered).to contain_exactly(active)
        end
      end
    end
  end
end

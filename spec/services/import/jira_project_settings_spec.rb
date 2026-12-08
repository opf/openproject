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

RSpec.describe Import::JiraProjectSettings do
  let(:project) { create(:project, enabled_module_names: %w[work_package_tracking]) }

  describe ".enable_backlogs" do
    subject(:enable_backlogs) { described_class.enable_backlogs(project) }

    before { allow(Rails.logger).to receive(:info) }

    it "enables the backlogs module for the project and logs it" do
      expect(project.enabled_module_names).not_to include("backlogs")
      expect { enable_backlogs }.to change { project.enabled_modules.count }.by(1)
      expect(project.reload.enabled_module_names).to include("backlogs")
      expect(Rails.logger).to have_received(:info).with("Enabled backlogs for project #{project.identifier}")
    end

    context "when the backlogs module is already enabled" do
      let(:project) { create(:project, enabled_module_names: %w[backlogs]) }

      it "keeps a single backlogs module and does not log" do
        expect { enable_backlogs }.not_to change { project.enabled_modules.count }
        expect(Rails.logger).not_to have_received(:info).with(/Enabled backlogs/)
      end
    end
  end

  describe ".enable_backlogs_for_story_points" do
    subject(:enable_backlogs) { described_class.enable_backlogs_for_story_points(project) }

    it "enables backlogs when a work package of the project has story points" do
      create(:work_package, project:, story_points: nil)
      create(:work_package, project:, story_points: 3)

      expect { enable_backlogs }.to change { project.enabled_modules.count }.by(1)
      expect(project.reload.enabled_module_names).to include("backlogs")
    end

    it "enables backlogs for story points of zero" do
      create(:work_package, project:, story_points: 0)

      expect { enable_backlogs }.to change { project.enabled_modules.count }.by(1)
      expect(project.reload.enabled_module_names).to include("backlogs")
    end

    it "does not enable backlogs when no work package of the project has story points" do
      create(:work_package, project:, story_points: nil)

      expect { enable_backlogs }.not_to change { project.enabled_modules.count }
      expect(project.reload.enabled_module_names).not_to include("backlogs")
    end

    it "does not enable backlogs for story points in other projects" do
      create(:work_package, story_points: 5)

      expect { enable_backlogs }.not_to change { project.enabled_modules.count }
      expect(project.reload.enabled_module_names).not_to include("backlogs")
    end
  end

  describe ".allow_multiple_active_sprints" do
    subject(:allow_multiple_active_sprints) { described_class.allow_multiple_active_sprints(project) }

    before { allow(Rails.logger).to receive(:warn) }

    it "allows multiple active sprints for the project and logs it" do
      expect { allow_multiple_active_sprints }
        .to change { project.reload.allow_multiple_active_sprints? }.from(false).to(true)
      expect(Rails.logger).to have_received(:warn)
        .with("Project #{project.identifier} has several active sprints, multiple active sprints are allowed")
    end

    context "when multiple active sprints are already allowed" do
      before { project.update!(allow_multiple_active_sprints: true) }

      it "does not update the project and does not log" do
        expect { allow_multiple_active_sprints }.not_to change { project.reload.updated_at }
        expect(Rails.logger).not_to have_received(:warn)
      end
    end
  end

  describe ".allow_multiple_active_sprints_if_several_active" do
    subject(:allow_multiple_active_sprints) { described_class.allow_multiple_active_sprints_if_several_active(project) }

    before { allow(Rails.logger).to receive(:warn) }

    it "allows multiple active sprints when the project has several active sprints and logs it" do
      create(:sprint, :active, project:)
      build(:sprint, :active, project:).save!(validate: false)

      expect { allow_multiple_active_sprints }
        .to change { project.reload.allow_multiple_active_sprints? }.from(false).to(true)
      expect(Rails.logger).to have_received(:warn)
        .with("Project #{project.identifier} has several active sprints, multiple active sprints are allowed")
    end

    it "leaves the setting alone when the project has a single active sprint" do
      create(:sprint, :active, project:)
      create(:sprint, :in_planning, project:)
      create(:sprint, :completed, project:)

      expect { allow_multiple_active_sprints }.not_to change { project.reload.allow_multiple_active_sprints? }
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "does not count active sprints of other projects" do
      create(:sprint, :active, project:)
      create(:sprint, :active, project: create(:project))

      expect { allow_multiple_active_sprints }.not_to change { project.reload.allow_multiple_active_sprints? }
      expect(Rails.logger).not_to have_received(:warn)
    end

    context "when multiple active sprints are already allowed" do
      before { project.update!(allow_multiple_active_sprints: true) }

      it "does not update the project and does not log" do
        create_list(:sprint, 2, :active, project:)

        expect { allow_multiple_active_sprints }.not_to change { project.reload.updated_at }
        expect(Rails.logger).not_to have_received(:warn)
      end
    end
  end
end

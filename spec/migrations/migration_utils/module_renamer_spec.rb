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
require Rails.root.join("db/migrate/migration_utils/module_renamer")

RSpec.describe Migration::MigrationUtils::ModuleRenamer, type: :model do # rubocop:disable RSpec/SpecFilePathFormat
  shared_let(:project_with_old) { create(:project, enabled_module_names: %w[old_module other_module]) }
  shared_let(:project_with_both_old) { create(:project, enabled_module_names: %w[old_module older_module]) }
  shared_let(:project_without_old) { create(:project, enabled_module_names: %w[other_module]) }

  def enabled_modules_of(project)
    EnabledModule.where(project:).pluck(:name)
  end

  def default_modules
    Setting.find_by!(name: "default_projects_modules").value
  end

  def default_modules_setting_exists?
    Setting.find_by(name: "default_projects_modules").present?
  end

  describe ".add_to_enabled" do
    it "enables the new module in projects that have the old module enabled" do
      described_class.add_to_enabled("new_module", "old_module")

      expect(enabled_modules_of(project_with_old)).to contain_exactly("old_module", "other_module", "new_module")
    end

    it "enables the new module only once in projects that have several of the old modules enabled" do
      described_class.add_to_enabled("new_module", %w[old_module older_module])

      expect(enabled_modules_of(project_with_both_old)).to contain_exactly("old_module", "older_module", "new_module")
    end

    it "does not enable the new module in projects without any of the old modules" do
      described_class.add_to_enabled("new_module", "old_module")

      expect(enabled_modules_of(project_without_old)).to contain_exactly("other_module")
    end

    it "does not enable the new module again in projects that already have it enabled" do
      EnabledModule.create!(project: project_with_old, name: "new_module")

      described_class.add_to_enabled("new_module", "old_module")

      expect(enabled_modules_of(project_with_old)).to contain_exactly("old_module", "other_module", "new_module")
    end
  end

  describe ".remove_from_enabled" do
    it "disables the module in all projects and keeps the other modules" do
      described_class.remove_from_enabled("old_module")

      expect(enabled_modules_of(project_with_old)).to contain_exactly("other_module")
      expect(enabled_modules_of(project_with_both_old)).to contain_exactly("older_module")
      expect(enabled_modules_of(project_without_old)).to contain_exactly("other_module")
    end

    it "disables several modules at once" do
      described_class.remove_from_enabled(%w[old_module older_module])

      expect(enabled_modules_of(project_with_both_old)).to be_empty
    end
  end

  describe ".add_to_default" do
    context "when one of the old modules is a default module" do
      before { Setting.default_projects_modules = %w[old_module other_module] }

      it "adds the new module and keeps the old one" do
        described_class.add_to_default("new_module", %w[old_module older_module])

        expect(default_modules).to contain_exactly("old_module", "other_module", "new_module")
      end

      it "adds several new modules at once" do
        described_class.add_to_default(%w[new_module newer_module], "old_module")

        expect(default_modules).to contain_exactly("old_module", "other_module", "new_module", "newer_module")
      end
    end

    context "when the new module already is a default module" do
      before { Setting.default_projects_modules = %w[old_module new_module] }

      it "does not add it again" do
        described_class.add_to_default("new_module", "old_module")

        expect(default_modules).to contain_exactly("old_module", "new_module")
      end
    end

    context "when none of the old modules is a default module" do
      before { Setting.default_projects_modules = %w[other_module] }

      it "does not add the new module" do
        described_class.add_to_default("new_module", "old_module")

        expect(default_modules).to contain_exactly("other_module")
      end
    end

    context "without a stored default modules setting" do
      it "does not create the setting" do
        described_class.add_to_default("new_module", "old_module")

        expect(default_modules_setting_exists?).to be false
      end
    end
  end

  describe ".remove_from_default" do
    context "with a stored default modules setting" do
      before { Setting.default_projects_modules = %w[old_module older_module other_module] }

      it "removes the module and keeps the others" do
        described_class.remove_from_default("old_module")

        expect(default_modules).to contain_exactly("older_module", "other_module")
      end

      it "removes several modules at once" do
        described_class.remove_from_default(%w[old_module older_module])

        expect(default_modules).to contain_exactly("other_module")
      end

      it "keeps the setting unchanged when the module is not a default module" do
        described_class.remove_from_default("unknown_module")

        expect(default_modules).to contain_exactly("old_module", "older_module", "other_module")
      end
    end

    context "without a stored default modules setting" do
      it "does not create the setting" do
        described_class.remove_from_default("old_module")

        expect(default_modules_setting_exists?).to be false
      end
    end
  end
end

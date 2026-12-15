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

RSpec.describe Automations::Register do
  describe ".triggers" do
    it "includes every implemented trigger" do
      expect(described_class.triggers)
        .to include(Automations::Triggers::Button, Automations::Triggers::StatusChanged)
    end
  end

  describe ".triggers_watching" do
    it "returns triggers watching a changed key (string keys accepted)" do
      expect(described_class.triggers_watching(["status_id"]))
        .to contain_exactly(Automations::Triggers::StatusChanged)
    end

    it "returns nothing when no trigger watches the changed keys" do
      expect(described_class.triggers_watching([:subject])).to be_empty
    end
  end

  describe ".any_trigger_watches?" do
    it "is true when a changed key is watched" do
      expect(described_class.any_trigger_watches?(["status_id"])).to be(true)
    end

    it "is false when no changed key is watched" do
      expect(described_class.any_trigger_watches?(["subject"])).to be(false)
    end
  end

  describe ".user_configurable_triggers" do
    context "with automations enabled", with_flag: { automations: true } do
      it "offers the event triggers too" do
        expect(described_class.user_configurable_triggers)
          .to include(Automations::Triggers::Button, Automations::Triggers::StatusChanged)
      end
    end

    context "with automations disabled (default)" do
      it "offers only the manual button trigger" do
        expect(described_class.user_configurable_triggers)
          .to contain_exactly(Automations::Triggers::Button)
      end
    end
  end
end

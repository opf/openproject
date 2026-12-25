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

RSpec.describe Redmine::MenuManager do
  describe ".items" do
    context "for the top_menu" do
      it "includes the expected items" do
        expect(described_class.items(:top_menu).map(&:name))
          .to include(:projects,
                      :activity,
                      :work_packages,
                      :calendar_view,
                      :gantt,
                      :team_planners,
                      :boards,
                      :news,
                      :cost_reports_global,
                      :meetings,
                      :help)
      end
    end

    context "for the account_menu" do
      it "includes the expected items" do
        expect(described_class.items(:account_menu).map(&:name))
          .to include(:my_page, :my_time, :my_profile, :my_account, :logout)
      end

      it "leaves out what is shared with others" do
        expect(described_class.items(:account_menu).map(&:name)).not_to include(:administration)
      end
    end

    context "for the personal_menu" do
      it "includes the expected items" do
        expect(described_class.items(:personal_menu).map(&:name)).to include(:my_page, :my_time)
      end
    end

    %i[top_menu global_menu].each do |menu|
      context "for personal items in the #{menu}" do
        it "leaves them to the user's own menu" do
          expect(described_class.items(menu).map(&:name)).not_to include(:my_page, :my_time, :planner)
        end
      end
    end

    context "for the project_menu" do
      it "includes the expected items" do
        expect(described_class.items(:project_menu).map(&:name))
          .to include(:overview,
                      :activity,
                      :roadmap,
                      :work_packages,
                      :ifc_models,
                      :calendar_view,
                      :gantt,
                      :team_planner_view,
                      :boards,
                      :backlogs,
                      :news,
                      :costs,
                      :budgets,
                      :forums,
                      :repository,
                      :documents,
                      :meetings,
                      :members,
                      :settings)
      end
    end

    context "for the global_menu" do
      it "includes the expected items" do
        expect(described_class.items(:global_menu).map(&:name))
          .to include(:home,
                      :projects,
                      :activity,
                      :work_packages,
                      :calendar_view,
                      :gantt,
                      :team_planners,
                      :boards,
                      :news,
                      :cost_reports_global,
                      :meetings)
      end
    end

    context "for the notifications_menu" do
      it "includes the expected items" do
        expect(described_class.items(:notifications_menu).map(&:name))
          .to include(:notification_grouping_select)
      end
    end

    context "for the my_menu" do
      it "includes the expected items" do
        expect(described_class.items(:my_menu).map(&:name))
          .to include(:account, :locale, :security, :access_tokens, :notifications)
      end
    end

    context "for the admin_menu" do
      it "includes the expected items" do
        expect(described_class.items(:admin_menu).map(&:name))
          .to include(:admin_overview,
                      :users,
                      :placeholder_users,
                      :groups,
                      :custom_fields,
                      :authentication,
                      :announcements)
      end

      it "has children defined for the authentication item" do
        expect(described_class.items(:admin_menu).find { |item| item.name == :authentication }.map(&:name))
          .to include(:authentication_settings,
                      :ldap_authentication,
                      :oauth_applications)
      end
    end
  end
end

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

require_relative "../../lib_static/open_project/feature_decisions"

# Add feature flags here via e.g.
#
#   OpenProject::FeatureDecisions.add :some_flag
#
# If the feature to be flag-guarded stems from a module, add an initializer
# to that module's engine:
#
#   initializer 'the_engine.feature_decisions' do
#     OpenProject::FeatureDecisions.add :some_flag
#   end

OpenProject::FeatureDecisions.add :built_in_oauth_applications,
                                  description: "Allows the display and use of built-in OAuth applications.",
                                  force_active: true

OpenProject::FeatureDecisions.add :minutes_styling_meeting_pdf,
                                  description: "Allow exporting a meeting with FITKO styling. " \
                                               "See #65124 for details."

OpenProject::FeatureDecisions.add :sprint_reports,
                                  description: "Enables sprint reporting within the backlogs module. " \
                                               "It shows a dashboard with various widgets regarding the sprint progress.",
                                  force_active: true

OpenProject::FeatureDecisions.add :ai_text_actions,
                                  description: "Enables the admin UI to manage AI text actions.",
                                  force_active: true

OpenProject::FeatureDecisions.add :work_package_multiple_categories,
                                  description: "Enables assigning multiple categories to a work package. " \
                                               "Experimental; the switch on the Versions and categories settings page " \
                                               "turns it on per instance. See FND-263."

OpenProject::FeatureDecisions.add :project_settings_estimation_unit,
                                  description: "Enables project settings for the unit of velocity, effort and capacity. " \
                                               "See AGILE-198 for details.",
                                  force_active: true

OpenProject::FeatureDecisions.add :progressive_web_app,
                                  description: "Lets OpenProject be installed as a desktop application (PWA). " \
                                               "See the SE-647 epic for details."

OpenProject::FeatureDecisions.add :team_managed_sprints,
                                  description: "Enables tracking the sprint status individually per project (team)." \
                                               "See AGILE-446 for details."

OpenProject::FeatureDecisions.add :work_package_concurrent_edit_merge,
                                  description: "Saves edits of different work package attributes made by several " \
                                               "users at the same time instead of refusing the later save as a conflict."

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

module Planner
  # Mounted once per page. Work packages are loaded and exchanged in the browser, so the controller looks
  # for their texts itself.
  class DiscussionsComponent < ApplicationComponent
    private

    def composer_data(target, test_selector)
      {
        "planner--discussions-target": target,
        action: "planner--discussions#save toggle->planner--discussions#discardDraft",
        test_selector:
      }
    end

    # Without the add-on, a private thread can't be shared, and so nobody be mentioned in it.
    def composer_class
      class_names("planner-discussion-composer", "planner-discussion-composer_unshareable" => !Mentionables.shareable?)
    end

    def message_field_arguments
      {
        name: "discussion[message]",
        label: t("planner.discussion.start"),
        submit_label: t("planner.discussion.send"),
        submit_selector: "planner-discussion-save",
        mentionables_path: mentionables_planner_discussions_path,
        mentions: true,
        autofocus: true
      }
    end
  end
end

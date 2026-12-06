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

module BasicData
  class AiTextActionSeeder < ModelSeeder
    self.model_class = AI::TextAction
    self.seed_data_model_key = "ai_text_actions"
    self.attribute_names_for_lookups = %i[label]

    def applicable?
      AI::TextAction.instance.none? && seed_data.all_references_exist?(all_required_references)
    end

    def lookup_existing_references
      models_data.each do |action_data|
        action = AI::TextAction.instance.find_by(label: action_data["label"])
        seed_data.store_reference(action_data["reference"], action) if action
      end
    end

    def model_attributes(action_data)
      {
        label: action_data["label"],
        prompt: action_data["prompt"],
        usage_scope: action_data["usage_scope"],
        position: action_data["position"],
        injects_type_template: true?(action_data["injects_type_template"])
      }
    end
  end
end

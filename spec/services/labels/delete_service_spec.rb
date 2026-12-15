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
require "services/base_services/behaves_like_delete_service"

RSpec.describe Labels::DeleteService, type: :model do
  it_behaves_like "BaseServices delete service" do
    before { allow(model_instance).to receive(:lock!) }
  end

  describe "with a real service call" do
    shared_let(:admin) { create(:admin) }

    let(:label) { create(:label) }
    let(:service) { described_class.new(user: admin, model: label) }

    it "removes the label and its labelings" do
      labeling = create(:labeling, label:)

      expect(service.call).to be_success
      expect(Label.where(id: label.id)).not_to exist
      expect(Labeling.where(id: labeling.id)).not_to exist
    end

    it_behaves_like "a delete service journalizing the affected work packages" do
      let(:record) { label }
      let(:service_user) { admin }
      let(:unaffected_record) { create(:label) }
      let(:job_class) { Labels::JournalizeDeletionJob }
      let(:job_arguments) { { label_id: label.id, label_name: label.name } }
      let(:affected_work_package_ids) { [create(:labeling, label:).labelable_id] }

      def add_affected_work_package
        create(:labeling, label:).labelable_id
      end
    end
  end
end

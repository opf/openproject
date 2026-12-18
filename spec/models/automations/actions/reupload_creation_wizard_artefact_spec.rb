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

RSpec.describe Automations::Actions::ReuploadCreationWizardArtefact do
  subject(:action) { described_class.new }

  let(:work_package) { build_stubbed(:work_package) }
  let(:actor) { build_stubbed(:user) }
  let(:changes) { { "status_id" => [1, 2] } }
  let(:context) do
    Automations::TriggerContext.new(work_packages: [work_package], changes:, comment: nil, actor:, operation: :update)
  end
  let(:service_class) { Projects::CreationWizard::ReuploadArtefactOnStatusChangesService }
  let(:service) { instance_double(service_class, call!: nil) }

  describe ".key" do
    it "is the action key" do
      expect(described_class.key).to eq(:reupload_creation_wizard_artefact)
    end
  end

  describe "#perform" do
    before do
      allow(service_class).to receive_messages(new: service, applicable?: applicable)
    end

    context "when the service is applicable" do
      let(:applicable) { true }

      it "runs the service as the actor on the changed work package" do
        action.perform(context)

        expect(service_class).to have_received(:new).with(current_user: actor, work_package:)
        expect(service).to have_received(:call!).with(changes:)
      end
    end

    context "when the service is not applicable" do
      let(:applicable) { false }

      it "does not instantiate or run the service" do
        action.perform(context)

        expect(service_class).not_to have_received(:new)
      end
    end
  end
end

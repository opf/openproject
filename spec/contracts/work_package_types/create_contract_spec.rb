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

module WorkPackageTypes
  RSpec.describe CreateContract do
    let(:user) { create(:admin) }
    let(:base_attributes) do
      { name: "O-Negative", is_milestone: true, is_in_roadmap: true, default_status_id: create(:status).id }
    end
    let(:attributes) { base_attributes }
    let(:model) { Type.new(attributes) }

    subject(:contract) { described_class.new(model, user, options: {}) }

    context "when the user isn't admin" do
      let(:user) { create(:user) }

      it "the contract is invalid" do
        expect(contract.validate).to be_falsey
      end

      it "adds and error to the contract" do
        contract.validate
        expect(contract.errors.details).to eq(base: [{ error: :error_unauthorized }])
      end
    end

    context "without a default status for the base workflow" do
      let(:attributes) { base_attributes.except(:default_status_id) }

      it "is invalid" do
        contract.validate
        expect(contract.errors.details[:default_status_id]).to eq([{ error: :blank }])
      end
    end

    context "with a default status that no longer exists" do
      let(:attributes) { base_attributes.merge(default_status_id: 0) }

      it "is invalid" do
        contract.validate
        expect(contract.errors.details[:default_status_id]).to eq([{ error: :does_not_exist }])
      end
    end

    context "with a read-only default status", with_ee: %i[readonly_work_packages] do
      let(:attributes) { base_attributes.merge(default_status_id: create(:status, is_readonly: true).id) }

      it "is invalid" do
        contract.validate
        expect(contract.errors.details[:default_status_id]).to eq([{ error: :readonly }])
      end
    end

    describe "name validations" do
      context "when name is blank" do
        let(:attributes) { base_attributes.merge(name: "") }

        it "the contract is invalid" do
          expect(contract.validate).to be_falsey
        end

        it "adds and error to the contract" do
          contract.validate
          expect(contract.errors.details[:name]).to eq([{ error: :blank }])
        end
      end

      context "when name is not unique (case insensitive)" do
        before { create(:type, name: "o-negative") }

        it "the contract is invalid" do
          expect(contract.validate).to be_falsey
        end

        it "adds and error to the contract" do
          contract.validate
          expect(contract.errors.details[:name]).to eq([{ error: :taken, value: attributes[:name] }])
        end
      end

      context "when name is too long" do
        let(:attributes) { base_attributes.merge(name: "A" * 300) }

        it "the contract is invalid" do
          expect(contract.validate).to be_falsey
        end

        it "adds and error to the contract" do
          contract.validate
          expect(contract.errors.details[:name]).to eq([{ count: 255, error: :too_long }])
        end
      end

      context "when is_in_milestone or is_in_roadmap aren't booleans" do
        let(:attributes) { base_attributes.merge(is_milestone: nil, is_in_roadmap: nil) }

        it "the contract is invalid" do
          expect(contract.validate).to be_falsey
        end

        it "adds and error to the contract" do
          contract.validate

          expect(contract.errors.details[:is_milestone]).to eq([{ error: :inclusion, value: nil }])
          expect(contract.errors.details[:is_in_roadmap]).to eq([{ error: :inclusion, value: nil }])
        end
      end
    end
  end
end

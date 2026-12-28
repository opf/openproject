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

RSpec.describe Queries::WorkPackages::Filter::ReporterFilter do
  describe "#autocomplete_options" do
    subject(:instance) { described_class.create!(context: build_stubbed(:query, project: nil)) }

    before { login_as create(:user) }

    it "restricts the candidates to users, mirroring #allowed_values" do
      expect(instance.autocomplete_options[:filters])
        .to contain_exactly({ name: "type", operator: "=", values: %w[User] })
    end
  end

  describe "where filter results" do
    subject(:filtered_work_packages) { WorkPackage.where(instance.where) }

    let(:instance) { described_class.create!(operator:, values:) }
    let(:values) { [] }

    let(:reporter) { create(:user) }
    let(:other_reporter) { create(:user) }

    let!(:work_package) { create(:work_package, reporter:) }
    let!(:other_work_package) { create(:work_package, reporter: other_reporter) }
    let!(:work_package_without_reporter) { create(:work_package, reporter: nil) }

    context "with the is operator and a user value" do
      let(:operator) { "=" }
      let(:values) { [reporter.id.to_s] }

      it "returns the reporter's work package" do
        expect(filtered_work_packages).to contain_exactly(work_package)
      end
    end

    context "with the is operator and the me value" do
      let(:operator) { "=" }
      let(:values) { [Queries::Filters::MeValue::KEY] }

      before { login_as(reporter) }

      it "returns the work package reported by the current user" do
        expect(filtered_work_packages).to contain_exactly(work_package)
      end
    end

    context "with the is not operator and a user value" do
      let(:operator) { "!" }
      let(:values) { [reporter.id.to_s] }

      it "returns the other work packages, including those without a reporter" do
        expect(filtered_work_packages).to contain_exactly(other_work_package, work_package_without_reporter)
      end
    end

    context "with the none operator" do
      let(:operator) { "!*" }

      it "returns the work packages without a reporter" do
        expect(filtered_work_packages).to contain_exactly(work_package_without_reporter)
      end
    end

    context "with the any operator" do
      let(:operator) { "*" }

      it "returns the work packages with a reporter" do
        expect(filtered_work_packages).to contain_exactly(work_package, other_work_package)
      end
    end
  end

  it_behaves_like "basic query filter" do
    let(:type) { :list_optional }
    let(:class_key) { :reporter_id }

    let(:current_user) { build_stubbed(:user) }
    let(:other_user) { build_stubbed(:user) }
    let(:principal_loader) { instance_double(Queries::WorkPackages::Filter::PrincipalLoader, user_values:) }
    let(:user_values) { [] }

    before do
      allow(Queries::WorkPackages::Filter::PrincipalLoader)
        .to receive(:new)
        .with(project)
        .and_return(principal_loader)
    end

    describe "#available?" do
      subject { instance }

      context "when not logged in" do
        before { allow(User).to receive(:current).and_return(User.anonymous) }

        it { is_expected.not_to be_available }

        context "with another user selectable" do
          let(:user_values) { [[nil, other_user.id.to_s]] }

          it { is_expected.to be_available }
        end
      end

      context "when being logged in" do
        before { allow(User).to receive(:current).and_return(current_user) }

        it "returns true without any selectable users" do
          expect(instance).to be_available
        end

        context "with another user selectable" do
          let(:user_values) { [[nil, other_user.id.to_s]] }

          it { is_expected.to be_available }
        end
      end
    end

    describe "#allowed_values" do
      let(:me_value) { [I18n.t(:label_me), Queries::Filters::MeValue::KEY] }

      context "when not logged in" do
        before { allow(User).to receive(:current).and_return(User.anonymous) }

        it "is empty without any selectable users" do
          expect(instance.allowed_values).to be_empty
        end

        context "with another user selectable" do
          let(:user_values) { [[nil, other_user.id.to_s]] }

          it "contains only that user" do
            expect(instance.allowed_values).to contain_exactly([nil, other_user.id.to_s])
          end
        end
      end

      context "when being logged in" do
        before { allow(User).to receive(:current).and_return(current_user) }

        it "contains only the me value without any selectable users" do
          expect(instance.allowed_values).to contain_exactly(me_value)
        end

        context "with another user selectable" do
          let(:user_values) { [[nil, other_user.id.to_s]] }

          it "contains the me value and the other user" do
            expect(instance.allowed_values).to contain_exactly(me_value, [nil, other_user.id.to_s])
          end
        end
      end
    end
  end
end

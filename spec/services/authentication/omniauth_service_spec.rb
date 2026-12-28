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

RSpec.describe Authentication::OmniauthService do
  shared_let(:auth_provider) { create(:oidc_provider_google) }
  let(:additional_info) do
    {}
  end
  let(:strategy) { instance_double(OmniAuth::Strategy, name: auth_provider.slug) }
  let(:auth_hash) do
    OmniAuth::AuthHash.new(
      provider: auth_provider.slug,
      uid: "123545",
      info: {
        name: "foo",
        email: auth_email,
        first_name: "foo",
        last_name: "bar"
      }.merge(additional_info)
    )
  end
  let(:auth_email) { "foo@bar.com" }
  let(:controller) { double("Controller", session: session_stub) }
  let(:session_stub) { [] }

  let(:instance) { described_class.new(strategy:, auth_hash:, controller:) }
  let(:user_attributes) { instance.send :build_omniauth_hash_to_user_attributes }

  describe "#contract" do
    before do
      allow(instance.contract)
        .to(receive(:validate))
        .and_return(valid)
    end

    context "if valid" do
      let(:valid) { true }

      it "calls the registration service" do
        expect(Users::RegisterUserService)
          .to(receive(:new))
          .with(kind_of(User))
          .and_call_original

        instance.call
      end
    end

    context "if invalid" do
      let(:valid) { false }

      it "does not call the registration service" do
        expect(Users::RegisterUserService)
          .not_to(receive(:new))

        expect(instance.contract)
          .to(receive(:errors))
          .and_return(["foo"])

        call = instance.call
        expect(call).to be_failure
        expect(call.errors).to eq ["foo"]
      end
    end
  end

  describe "activation of users" do
    let(:call) { instance.call }

    context "with an active found user" do
      shared_let(:user) { create(:user, login: "foo@bar.com", identity_url: "#{auth_provider.slug}:123545") }

      it "does not call register user service and logs in the user" do
        allow(Users::RegisterUserService).to receive(:new)

        expect(OpenProject::OmniAuth::Authorization)
          .to(receive(:after_login!))
          .with(user, auth_hash, instance)

        expect(call).to be_success
        expect(call.result).to eq user
        expect(call.result.firstname).to eq "foo"
        expect(call.result.lastname).to eq "bar"
        expect(call.result.mail).to eq "foo@bar.com"

        expect(Users::RegisterUserService).not_to have_received(:new)
      end

      context "if the user is to become admin" do
        let(:additional_info) { { admin: true } }

        it "updates the user" do
          expect(user).not_to be_admin
          expect(call).to be_success
          expect(call.result).to eq user
          expect(call.result).to be_admin
        end

        context "if the user cannot be updated for some reason" do
          let(:stub) { instance_double(Users::UpdateService) }

          it "fails the request" do
            allow(Users::UpdateService).to receive(:new).and_return(stub)
            allow(stub).to receive(:call).and_return(ServiceResult.failure(message: "Oh noes!"))

            expect(call).not_to be_success
            expect(call.result).to be_nil
            expect(user.reload).not_to be_admin
          end
        end
      end

      context "if the user is the last admin and is about to be revoked" do
        let(:additional_info) { { admin: false } }

        it "does not revoke admin status" do
          user.update!(admin: true)
          expect(user).to be_admin

          expect(call).not_to be_success
          expect(call.result).to eq user
          expect(user.reload).to be_admin
          expect(call.errors.details[:base]).to contain_exactly({ error: :one_must_be_active })
        end
      end

      context "if the user is not the last admin and is about to be revoked" do
        let!(:other_admin) { create(:admin) }
        let(:additional_info) { { admin: false } }

        it "revokes admin status" do
          user.update!(admin: true)
          expect(user).to be_admin

          expect(call).to be_success
          expect(call.result).to eq user
          expect(user.reload).not_to be_admin
        end
      end
    end

    context "without remapping allowed" do
      let!(:user) { create(:user, login: "foo@bar.com") }

      shared_examples_for "no lookup by login" do
        it "does not look for the user by login" do
          allow(Users::RegisterUserService).to receive(:new).and_call_original

          expect(call).not_to be_success
          expect(call.result.firstname).to eq "foo"
          expect(call.result.lastname).to eq "bar"
          expect(call.result.mail).to eq "foo@bar.com"
          expect(call.result).not_to eq user
          expect(call.result).to be_new_record
          expect(call.result.errors[:login]).to eq ["has already been taken."]

          expect(Users::RegisterUserService).to have_received(:new)
        end
      end

      it_behaves_like "no lookup by login"

      context "when only another provider allows remapping" do
        before { create(:oidc_provider, allow_remapping_of_existing_users: true) }

        it_behaves_like "no lookup by login"
      end
    end

    context "with an active user remapped" do
      let!(:user) { create(:user, login: auth_email.downcase) }

      before { auth_provider.update!(allow_remapping_of_existing_users: true) }

      shared_examples_for "a successful remapping of foo" do
        before do
          allow(Users::RegisterUserService).to receive(:new)
          allow(OpenProject::OmniAuth::Authorization)
            .to(receive(:after_login!))
            .with(user, auth_hash, instance)
        end

        it "does not call register user service and logs in the user" do
          aggregate_failures "Service call" do
            expect(call).to be_success
            expect(call.result).to eq user
            expect(call.result.firstname).to eq "foo"
            expect(call.result.lastname).to eq "bar"
            expect(call.result.login).to eq auth_email
            expect(call.result.mail).to eq auth_email
          end

          user.reload

          aggregate_failures "User attributes" do
            expect(user.firstname).to eq "foo"
            expect(user.lastname).to eq "bar"
            expect(user.identity_url).to eq "#{auth_provider.slug}:123545"
          end

          aggregate_failures "Message expectations" do
            expect(OpenProject::OmniAuth::Authorization)
              .to(have_received(:after_login!))

            expect(Users::RegisterUserService).not_to have_received(:new)
          end
        end
      end

      context "with an all lower case login on the IdP side" do
        it_behaves_like "a successful remapping of foo"
      end

      context "with a partially upper case login on the IdP side" do
        let(:auth_email) { "FoO@Bar.COM" }

        it_behaves_like "a successful remapping of foo"
      end

      context "when the user authenticates through LDAP" do
        let!(:user) { create(:user, login: auth_email.downcase, ldap_auth_source: create(:ldap_auth_source)) }

        it_behaves_like "a successful remapping of foo"
      end

      shared_examples_for "a skipped remapping" do
        it "does not log in the existing user" do
          expect(call).not_to be_success
          expect(call.result).not_to eq user
          expect(call.result.errors[:login]).to eq ["has already been taken."]
        end
      end

      context "when the user is already linked to the same provider" do
        let!(:user) do
          create(:user, login: auth_email.downcase, identity_url: "#{auth_provider.slug}:legitimate-subject")
        end

        it_behaves_like "a skipped remapping"

        it "keeps the existing link" do
          call

          expect(user.reload.user_auth_provider_links.sole.external_id).to eq "legitimate-subject"
        end
      end

      context "when the user is linked to another provider" do
        let(:other_provider) { create(:oidc_provider) }
        let!(:user) do
          create(:user, login: auth_email.downcase, identity_url: "#{other_provider.slug}:other-subject")
        end

        it_behaves_like "a successful remapping of foo"

        it "keeps the link to the other provider" do
          call

          expect(user.reload.user_auth_provider_links.map(&:auth_provider))
            .to contain_exactly(other_provider, auth_provider)
        end
      end

      context "when the user is locked" do
        let!(:user) { create(:locked_user, login: auth_email.downcase) }

        it_behaves_like "a skipped remapping"

        it "does not add a link" do
          call

          expect(user.reload.user_auth_provider_links).to be_empty
          expect(user).to be_locked
        end
      end
    end

    describe "assuming registration/activation worked" do
      let(:register_call) { ServiceResult.new(success: register_success, message: register_message) }
      let(:register_success) { true }
      let(:register_message) { "It worked!" }

      before do
        expect(Users::RegisterUserService).to receive_message_chain(:new, :call).and_return(register_call)
      end

      describe "with a new user" do
        it "calls the register service" do
          expect(call).to be_success

          # The user might get activated in the register service
          expect(instance.user).not_to be_active
          expect(instance.user).to be_new_record

          # Expect notifications to be present (Regression #38066)
          expect(instance.user.notification_settings).not_to be_empty
        end
      end
    end
  end

  describe "#identity_url_from_omniauth" do
    let(:auth_hash) { { provider:, uid: "veryuniqueid", info: {} } }

    subject { instance.send(:identity_url_from_omniauth) }

    context "when provider is developer" do
      let(:provider) { "developer" }

      it "returns nil" do
        expect(subject).to be_nil
      end
    end

    context "when provider is not developer" do
      let(:provider) { "another_provider_slug" }

      it "returns the correct identity_url" do
        expect(subject).to eql("another_provider_slug:veryuniqueid")
      end

      context "with uid mapped from info" do
        let(:auth_hash) { { provider:, uid: "veryuniqueid", info: { uid: "internal" } } }

        it "returns the correct identity_url" do
          expect(subject).to eql("#{provider}:internal")
        end
      end
    end
  end
end

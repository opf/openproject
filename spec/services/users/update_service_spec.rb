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
require "services/base_services/behaves_like_update_service"

RSpec.describe Users::UpdateService do
  it_behaves_like "BaseServices update service" do
    # The user service also tries to save the preferences
    before do
      allow(model_instance.pref).to receive(:save).and_return(true)
    end
  end

  describe "admin elevations" do
    shared_let(:project) { create(:project) }

    let(:current_user) { create(:admin) }
    let(:update_user) { create(:admin) }
    let!(:elevation) { create(:admin_elevation_session, user: update_user, project:) }

    subject { described_class.new(model: update_user, user: current_user).call(**attributes) }

    context "when the user is demoted" do
      let(:attributes) { { admin: false } }

      it "ends the elevations of the user", :aggregate_failures do
        freeze_time do
          expect(subject).to be_success

          expect(elevation.reload.ended_at).to eq(Time.current)
        end
      end
    end

    context "when the demotion fails" do
      let(:current_user) { create(:user) }
      let(:attributes) { { admin: false } }

      it "does not end the elevations of the user", :aggregate_failures do
        expect(subject).not_to be_success

        expect(elevation.reload.ended_at).to be_nil
      end
    end

    context "when another attribute of the admin changes" do
      let(:attributes) { { firstname: "New" } }

      it "does not end the elevations of the user", :aggregate_failures do
        expect(subject).to be_success

        expect(elevation.reload.ended_at).to be_nil
      end
    end
  end

  describe "updating attributes" do
    let(:instance) { described_class.new(model: update_user, user: current_user) }
    let(:current_user) { create(:admin) }
    let(:update_user) { create(:user, mail: "correct@example.org") }

    subject { instance.call(**attributes) }

    context "when the anonymous user updates its own profile" do
      let(:current_user) { User.anonymous }
      let(:update_user) { current_user }
      let(:attributes) { { firstname: "Changed", lastname: "Name" } }

      it "denies the update and preserves the shared profile" do
        original_name = update_user.slice(:firstname, :lastname)

        expect(subject).to be_failure
        expect(subject.errors.symbols_for(:base)).to include(:error_unauthorized)
        expect(update_user.reload.slice(:firstname, :lastname)).to eq(original_name)
      end
    end

    context "when invalid" do
      let(:attributes) { { mail: "invalid" } }

      it "fails to update" do
        expect(subject).not_to be_success

        update_user.reload
        expect(update_user.mail).to eq("correct@example.org")

        expect(subject.errors.symbols_for(:mail)).to match_array(%i[email])
      end
    end

    context "when valid" do
      let(:attributes) { { mail: "new@example.org" } }

      it "updates the user" do
        expect(subject).to be_success

        update_user.reload
        expect(update_user.mail).to eq("new@example.org")
      end

      context "if current_user is no admin" do
        let(:current_user) { build_stubbed(:user) }

        it "is unsuccessful" do
          expect(subject).not_to be_success
        end
      end
    end

    context "when valid status" do
      let(:attributes) { { status: Principal.statuses[:locked] } }

      it "updates the user" do
        expect(subject).to be_success

        update_user.reload
        expect(update_user).to be_locked
      end

      context "if current_user is no admin" do
        let(:current_user) { build_stubbed(:user) }

        it "is unsuccessful" do
          expect(subject).not_to be_success
        end
      end
    end

    describe "updating prefs" do
      let(:attributes) { { pref: { increase_theme_contrast: 0 } } }

      before do
        allow(update_user).to receive(:save).and_return(user_save_result)
      end

      context "if the user was updated calls the prefs" do
        let(:user_save_result) { true }

        before do
          expect(update_user.pref).to receive(:save).and_return(pref_save_result)
        end

        context "and the prefs can be saved" do
          let(:pref_save_result) { true }

          it "returns a successful call" do
            expect(subject).to be_success
          end
        end

        context "and the prefs can not be saved" do
          let(:pref_save_result) { false }

          it "returns an erroneous call" do
            expect(subject).not_to be_success
          end
        end
      end

      context "if the user was not saved" do
        let(:user_save_result) { false }

        it "does not call #prefs.save" do
          expect(update_user.pref).not_to receive(:save)
          expect(subject).not_to be_success
        end
      end
    end
  end

  describe "changing the email", with_settings: { autologin: 1 } do
    let(:update_user) { create(:user, mail: "old@example.org") }
    let(:current_user) { create(:admin) }
    let(:current_session) { nil }
    let(:attributes) { { mail: "new@example.org" } }
    let!(:recovery_token) { create(:recovery_token, user: update_user) }
    let!(:invitation_token) { create(:invitation_token, user: update_user) }
    let!(:autologin_token) { create(:autologin_token, user: update_user) }
    let!(:user_session) { create(:user_session, user: update_user) }

    subject(:result) do
      described_class
        .new(model: update_user, user: current_user)
        .with_state(session: current_session)
        .call(**attributes)
    end

    shared_examples "revokes all tokens" do
      it "drops recovery, invitation, and autologin tokens" do
        expect(result).to be_success
        expect(Token::Recovery.where(user: update_user)).to be_empty
        expect(Token::Invitation.where(user: update_user)).to be_empty
        expect(Token::AutoLogin.where(user: update_user)).to be_empty
      end
    end

    shared_examples "keeps all access" do
      it "keeps tokens and sessions" do
        expect(result).to be_success
        expect(Token::Recovery.where(user: update_user)).to exist
        expect(Token::Invitation.where(user: update_user)).to exist
        expect(Token::AutoLogin.where(user: update_user)).to exist
        expect(Sessions::UserSession.for_user(update_user)).to exist
      end
    end

    context "when an admin changes the email of another user" do
      it_behaves_like "revokes all tokens"

      it "drops all sessions of that user" do
        expect(result).to be_success
        expect(Sessions::UserSession.for_user(update_user)).to be_empty
      end

      context "with a preference change" do
        let(:attributes) { { mail: "new@example.org", pref: { comments_sorting: "desc" } } }

        it_behaves_like "revokes all tokens"

        it "saves the preference and drops all sessions" do
          expect(result).to be_success
          expect(update_user.pref.reload.comments_sorting).to eq("desc")
          expect(Sessions::UserSession.for_user(update_user)).to be_empty
        end
      end

      context "when the update fails" do
        let(:attributes) { { mail: "invalid" } }

        it "keeps tokens and sessions" do
          expect(result).not_to be_success
          expect(update_user.reload.mail).to eq("old@example.org")
          expect(Token::Recovery.where(user: update_user)).to exist
          expect(Token::Invitation.where(user: update_user)).to exist
          expect(Token::AutoLogin.where(user: update_user)).to exist
          expect(Sessions::UserSession.for_user(update_user)).to exist
        end
      end
    end

    context "when users change their own email" do
      let(:current_user) { update_user }
      let(:attributes) { { mail: "new@example.org", current_password_input: "adminADMIN!" } }

      it_behaves_like "revokes all tokens"

      it "drops all sessions without a current session" do
        expect(result).to be_success
        expect(Sessions::UserSession.for_user(update_user)).to be_empty
      end

      context "with a current session" do
        let(:current_session_id) { Rack::Session::SessionId.new("current") }
        let(:current_session) { instance_double(ActionDispatch::Request::Session, id: current_session_id) }
        let!(:own_session) { create(:user_session, user: update_user, session_id: current_session_id.private_id) }

        it "drops only the other sessions" do
          expect(result).to be_success
          expect(Sessions::UserSession.for_user(update_user).pluck(:session_id))
            .to contain_exactly(current_session_id.private_id)
        end
      end
    end

    context "when the system user changes the email" do
      let(:current_user) { User.system }

      it_behaves_like "keeps all access"
    end

    context "when a service account changes the email" do
      let(:current_user) { create(:service_account, admin: true) }

      it_behaves_like "keeps all access"
    end

    context "when only the name changes" do
      let(:attributes) { { firstname: "Renamed" } }

      it_behaves_like "keeps all access"
    end
  end
end

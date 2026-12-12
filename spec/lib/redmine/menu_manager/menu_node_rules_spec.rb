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

RSpec.describe Redmine::MenuManager::MenuNodeRules do
  subject(:rules) { Class.new { include Redmine::MenuManager::MenuNodeRules }.new }

  let(:project) { nil }
  let(:root_node) { menu_item(:root, nil) }
  let(:children) { [menu_item(:first, "/first"), menu_item(:second, "/second", if: proc { false }), menu_item(:third, "/third")] }

  def menu_item(name, url, **options)
    Redmine::MenuManager::MenuItem.new(name, url, options)
  end

  before do
    children.each { root_node << it }
    allow(Redmine::MenuManager).to receive(:items).with(:test_menu, project).and_return(root_node)
  end

  describe "#first_level_menu_items_for" do
    it "returns the registered nodes the resolver keeps" do
      expect(rules.first_level_menu_items_for(:test_menu)).to eq(children.values_at(0, 2))
    end

    it "yields each of them" do
      expect { |b| rules.first_level_menu_items_for(:test_menu, &b) }
        .to yield_successive_args(*children.values_at(0, 2))
    end

    context "with a project" do
      let(:project) { build_stubbed(:project) }
      let(:children) { [menu_item(:skipped, "/skipped", skip_permissions_check: true), menu_item(:denied, "/denied")] }

      current_user { build_stubbed(:user) }

      before do
        mock_permissions_for(current_user, &:forbid_everything)
        allow(Authorization).to receive(:permissions_for).and_return([])
      end

      it "checks permissions for the current user by default" do
        expect(rules.first_level_menu_items_for(:test_menu, project).map(&:name)).to eq([:skipped])
      end

      context "when the current user may see every item" do
        before { allow(current_user).to receive(:allowed_based_on_permission_context?).and_return(true) }

        it "checks permissions for the given user instead" do
          expect(rules.first_level_menu_items_for(:test_menu, project).map(&:name)).to eq(%i[skipped denied])
          expect(rules.first_level_menu_items_for(:test_menu, project, nil).map(&:name)).to eq([:skipped])
        end
      end
    end
  end

  describe "#allowed_node?" do
    it "agrees with the resolver" do
      expect(rules.allowed_node?(children[0], nil, nil)).to be(true)
      expect(rules.allowed_node?(children[1], nil, nil)).to be(false)
    end
  end

  describe "#visible_node?" do
    it "is true without hidden menu items" do
      expect(rules.visible_node?(:test_menu, children[0])).to be(true)
    end

    context "when the node is hidden by configuration",
            with_config: { "hidden_menu_items" => { "test_menu" => ["first"] } } do
      it "is false" do
        expect(rules.visible_node?(:test_menu, children[0])).to be(false)
      end
    end
  end
end

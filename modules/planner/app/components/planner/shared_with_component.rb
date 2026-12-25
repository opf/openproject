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
  class SharedWithComponent < ApplicationComponent
    include OpPrimer::ComponentHelpers

    def initialize(link:, user:, private_notice: false)
      super()
      @link = link
      @user = user
      @private_notice = private_notice
    end

    def render? = others.any? || @private_notice

    private

    attr_reader :link, :user

    def label
      return t("planner.text_todo.shared_with", names: names_of(others)) if link.user == user

      owner = link.user.name
      also_with = others - [link.user]
      return t("planner.text_todo.shared_by", name: owner) if also_with.empty?

      t("planner.text_todo.shared_by_also_with", name: owner, names: names_of(also_with))
    end

    def names_of(users) = users.map(&:name).to_sentence

    def others = @others ||= Sharing.new(link).participants - [user]
  end
end

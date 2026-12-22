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

module OpenProject::JournalFormatter::CauseCommentDeliveryRendering
  private

  def comment_delivery_cause?
    cause["type"] == Journal::CausedByCommentDelivery::TYPE
  end

  def comment_delivery_message
    delivery = WorkPackages::CommentAudiences.recorded_delivery(delivery_cause)
    return caused_change if delivery.nil?

    html? ? comment_delivery_html(delivery) : [delivery.label, delivery.reason].compact.join(": ")
  end

  def comment_delivery_html(delivery)
    [content_tag(:strong, link_to(delivery.label, delivered_comment_path)), h(delivery.reason).presence].compact.join(": ")
  end

  def delivery_cause = Journal::CausedByCommentDelivery.from(cause)

  def delivered_comment_path
    "#{project_work_package_path(@journal.project, @journal.journable)}/activity#comment-#{delivery_cause.journal_id}"
  end
end

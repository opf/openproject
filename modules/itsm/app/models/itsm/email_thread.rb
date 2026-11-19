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

module ITSM
  class EmailThread < ApplicationRecord
    belongs_to :work_package, optional: false
    has_many :messages, class_name: "ITSM::EmailMessage", foreign_key: :thread_id, inverse_of: :thread, dependent: :delete_all

    normalizes :requester_email, with: EmailAddress::NORMALIZE
    normalizes :recipients, with: EmailAddress::NORMALIZE_ALL

    validates :work_package, uniqueness: true
    validates :requester_email, presence: true

    scope :in_project, ->(project) { joins(:work_package).where(work_packages: { project_id: project.id }) }
    scope :with_participant, ->(address) { where(requester_email: address).or(where("? = ANY(recipients)", address)) }

    def sent_confirmation = messages.confirmations.sent.order(:id).first

    def unsent_confirmation = messages.confirmations.where.not(status: :sent).order(:id).first_or_initialize

    def sent_reply(journal) = messages.replies_to(journal).sent.first

    def unsent_reply(journal) = messages.replies_to(journal).where.not(status: :sent).first_or_initialize

    def inbound_message_ids = messages.inbound.order(:created_at, :id).pluck(:message_id)
  end
end

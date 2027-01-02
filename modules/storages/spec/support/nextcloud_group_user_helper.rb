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

module NextcloudGroupUserHelper
  def create_group(authentication, storage, group)
    authentication.call(storage:, http_options: { headers: { "OCS-APIRequest" => "true" } }) do |http|
      http.post(Storages::UrlBuilder.url(storage.uri, "ocs/v1.php/cloud/groups"),
                form: { "groupid" => group })
    end
  end

  def remove_group(authentication, storage, group)
    authentication.call(storage:, http_options: { headers: { "OCS-APIRequest" => "true" } }) do |http|
      http.delete(Storages::UrlBuilder.url(storage.uri, "/ocs/v1.php/cloud/groups", group))
    end
  end

  def remote_user_acls(auth_strategy, storage, folder)
    response = Storages::Adapters::Authentication[auth_strategy].call(
      storage:,
      http_options: { headers: { "Accept" => "application/xml", "OCS-APIRequest" => "true" } }
    ) do |http|
      http.request(:propfind, folder_uri(folder, storage), xml: request_xml).raise_for_status
    end

    acls = response.xml.xpath("//nc:acl-list").children.filter_map do |acl|
      next if acl.xpath("nc:acl-mapping-type").inner_text == "group"

      [acl.xpath("nc:acl-mapping-id").inner_text, acl.xpath("nc:acl-permissions").inner_text.to_i]
    end.to_h

    acls.transform_values { reverse_bitmask(it) }
  end

  private

  def folder_uri(folder, storage)
    Storages::UrlBuilder.url(storage.uri, "remote.php/dav/files", storage.username, folder.location)
  end

  def reverse_bitmask(acl)
    Storages::Adapters::Providers::Nextcloud::Commands::SetPermissionsCommand::PERMISSIONS_MAP.filter_map do |(permission, bit)|
      next if acl & bit != bit

      permission
    end
  end

  def request_xml
    Nokogiri::XML::Builder.new do |xml|
      xml["d"].propfind(
        "xmlns:d" => "DAV:", "xmlns:oc" => "http://owncloud.org/ns", "xmlns:nc" => "http://nextcloud.org/ns"
      ) do
        xml["d"].prop { xml["nc"].send(:"acl-list") }
      end
    end.to_xml
  end
end

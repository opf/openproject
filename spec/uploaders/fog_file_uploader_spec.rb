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

require "spec_helper"

RSpec.describe FogFileUploader,
               with_config: {
                 attachments_storage: :fog,
                 fog: {
                   directory: MockCarrierwave.bucket,
                   credentials: MockCarrierwave.credentials
                 }
               } do
  let(:model) { Attachment.new }
  let(:uploader) { described_class.new(model, :file) }
  let(:content) { "a" * 500_000 } # larger than fog-aws/excon's chunk size to exercise multiple reads

  before do
    uploader.fog_credentials = MockCarrierwave.credentials
    uploader.fog_directory = MockCarrierwave.bucket

    file = CarrierWave::SanitizedFile.new(
      tempfile: StringIO.new(content),
      filename: "test.bin",
      content_type: "application/octet-stream"
    )

    uploader.store!(file)
  end

  describe "#stream_to" do
    it "writes the remote object's content to the given IO without buffering it as a whole" do
      # CarrierWave::SanitizedFile#read is what buffers a whole remote file into memory
      # (see CarrierWave::Storage::Fog::File#read); #stream_to must not go through it.
      # rubocop:disable-next RSpec/AnyInstance
      expect_any_instance_of(CarrierWave::SanitizedFile).not_to receive(:read)

      io = StringIO.new
      uploader.stream_to(io)

      expect(io.string).to eq(content)
    end
  end

  describe "#local_file" do
    it "downloads the stored file under its original filename" do
      file = uploader.local_file

      expect(File.basename(file.path)).to eq("test.bin")
      expect(file.read).to eq(content)
    end

    it "returns the whole content on every call" do
      uploader.local_file.read

      expect(uploader.local_file.read).to eq(content)
    end

    context "when the stored file is empty" do
      let(:empty_file) { Tempfile.create(["empty", ".txt"]) }

      before do
        uploader.store!(File.open(empty_file.path))
      end

      after do
        File.unlink(empty_file.path)
      end

      it "returns an empty file" do
        expect(uploader.local_file.read).to eq("")
      end
    end

    context "when the file is missing from the storage" do
      # This test artificially deletes only the stored object, the uploader still references it.
      before do
        uploader.file.delete
      end

      it "returns nil and removes the download directory" do
        expect { expect(uploader.local_file).to be_nil }
          .not_to change { Dir.glob(File.join(described_class.cache_dir, "*")) }
      end
    end

    context "when the uploader has no file" do
      before do
        uploader.remove!
      end

      it "returns nil" do
        expect(uploader.local_file).to be_nil
      end
    end

    it "removes the downloaded copy when the executor completes" do
      path = Rails.application.executor.wrap do
        file = uploader.local_file
        expect(file.read).to eq(content)
        file.path
      end

      expect(File).not_to exist(File.dirname(path))
    end

    it "downloads the file again after the cleanup" do
      2.times do
        expect(Rails.application.executor.wrap { uploader.local_file.read }).to eq(content)
      end
    end

    it "keeps a file that was cached and not downloaded" do
      cached_uploader = described_class.new(model, :file)
      cached_uploader.cache!(CarrierWave::SanitizedFile.new(tempfile: StringIO.new(content), filename: "cached.bin"))

      path = Rails.application.executor.wrap { cached_uploader.local_file.path }

      expect(File).to exist(path)
    end

    it "keeps the remote file when the downloaded file is stored again" do
      Rails.application.executor.wrap do
        uploader.local_file
        uploader.store!
      end

      stored_uploader = described_class.new(model, :file)
      stored_uploader.fog_credentials = MockCarrierwave.credentials
      stored_uploader.fog_directory = MockCarrierwave.bucket
      stored_uploader.retrieve_from_store!("test.bin")

      expect(stored_uploader.file).to exist
    end
  end
end

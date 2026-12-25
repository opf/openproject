---
status: "proposed"
date: 2026-12-15
decision-makers:
  - TBD
consulted:
  - Klaus Zanders
informed:
  - OP Development Team (parties interested through looking at this ADR)
---

# Replace CarrierWave with Shrine, keeping all stored files where they are

## Context and Problem Statement

OpenProject stores attachments and custom style assets (logos, favicons, export fonts, …) with `carrierwave ~> 2.2.7`,
`carrierwave_direct ~> 3.0.0` for direct browser uploads, and `fog-aws` for S3-compatible storage. CarrierWave is one major
version behind (3.1.4 is current, 4.0.0.rc was released in October 2026), and `carrierwave_direct` had its last release and
commit in June 2021.

Upgrading is harder than a version bump because of how we use CarrierWave today:

- **The storage key is not stored anywhere.** The `attachments.file` column holds only the sanitized basename. The full key
  is computed at runtime from the uploader's `store_dir`:

  ```text
  uploads/attachment/file/<attachment_id>/<attachments.file>         # S3 (fog)
  <attachments_storage_path>/attachment/file/<id>/<attachments.file> # local disk
  uploads/custom_style/<mount>/<id>/<name>                           # 15 CustomStyle mounts
  uploads/direct_uploads/attachment/<id>/<name>                      # carrierwave_direct staging
  ```

  Every customer installation has its files at these locations. Whatever library we use must find them there.
- **We reach into CarrierWave internals** in several places, which is the lock-in we want to get out of:
  - `CarrierWave::SanitizedFile.new(nil).send(:sanitize, name)` (a private method) to pre-compute the `file` column for
    direct uploads
  - `CarrierWave::SanitizedFile.sanitize_regexp` in the Jira wiki markup importer
  - overrides of `cache!` / `move_to_cache` (`FogFileUploader::MovableSource`) to move large tempfiles into the cache
  - CarrierWave's cache directory naming (`cache_id` pattern, `CarrierWave.tmp_path`, `generate_cache_id`) in our cleanup code
  - fog's streaming API for downloads
  - writing the mounted column directly (`model[:file] = ...`) to point a record at an already-uploaded object
- **Direct uploads are expensive.** The browser uploads to a staging key, then `FinishDirectUploadService` downloads the
  staged object to the worker and re-uploads it to the final key.
- **The sanitized filename is part of a wider contract.** `AttachmentFilter` resolves `<img src>` in user-authored text
  against `attachments.file`, and the Jira importer predicts stored names with CarrierWave's regexp. The sanitization rule
  (`/[^[:word:]\.\-\+]/` → `_`, unicode letters kept) therefore affects content, not just storage.

Which file storage library should OpenProject use going forward, given that customers must not have to move any stored data?

## Decision Drivers

- **No data migration in customers' storage (hard constraint).** Existing objects in S3 and files on local disk must stay
  readable at their current locations. A database-only migration (adding or backfilling columns) is acceptable. Copying or
  moving potentially terabytes of objects is not.
- **No patching of library internals.** We do not want to recreate today's lock-in with the next library.
- Both storage backends must work: S3-compatible object storage and local disk (packaged and Docker installations).
- Direct uploads with a size limit enforced by the storage service, and no download/re-upload through our workers.
- Long-term maintenance: active upstream, no abandoned dependencies.
- Migration effort and impact on our domain models (`Attachment`, `CustomStyle`).

## Considered Options

- Upgrade to CarrierWave 3 (or 4)
- Migrate to Shrine
- Migrate to ActiveStorage

## Decision Outcome

Chosen option: "Migrate to Shrine". It is the only option that meets the hard constraint for **both** storage backends
without patching library internals, and it removes the root cause of today's lock-in.

- Shrine persists the full location of every file per record (`file_data` JSON column). A one-time, DB-only backfill writes
  the existing key of every file into that column. From then on, the key lives in the database, not in code. Future changes
  to the key scheme, or to the library, no longer depend on reproducing a derivation rule.
- Existing files are read where they are, both from S3 and from local disk. Verified by spikes, see
  [More Information](#more-information).
- Our domain models stay ours. `Attachment` keeps all its columns (container, author, status, digest, journaling,
  direct-upload states). Shrine only owns the `file_data` column.
- Shrine uses `aws-sdk-s3` directly (no fog), supports direct uploads via a presigned POST policy (S3-enforced size limit),
  and promotes direct uploads to their final location with a server-side S3 copy.
- Shrine has an official, documented [migration path from CarrierWave](https://shrinerb.com/docs/carrierwave). We follow
  its approach of pointing records at their existing locations, but not its dual-write phase.
- The switch happens in a single release, without dual-writing CarrierWave and Shrine columns. OpenProject is
  self-hosted software: customers upgrade at their own pace and skip releases, so we cannot rely on an intermediate
  dual-write release ever being deployed. The migration must therefore be self-contained. The backfill only needs
  existing columns (location `attachment/file/<id>/<file>`, metadata from `filename`, `filesize`, `content_type`), so it
  is plain SQL and runs inside the migration. There is no window in which records lack `file_data`.

CarrierWave 3 was not chosen because it keeps every lock-in point, still derives keys at runtime, and 4.0 is already in RC.
We would face the same upgrade again shortly. ActiveStorage was not chosen because its disk service cannot serve the
existing local-disk layout without moving files or overriding a private method, and because it would add a blob and an
attachment record behind every `Attachment`.

### Consequences

- Good, because the database becomes the single source of truth for where each file lives. Key derivation leaves the code.
- Good, because no customer has to touch their bucket or attachment directory.
- Good, because we drop `carrierwave`, `carrierwave_direct` (abandoned) and fog for file storage, and with them all
  overrides of CarrierWave internals.
- Good, because direct uploads no longer pass through our workers. Promotion is a server-side S3 copy, with multipart copy
  above 100 MB.
- Good, because `Attachment` and `CustomStyle` keep their domain shape.
- Neutral, because the filename sanitizer becomes our own code. Today we call CarrierWave's private method for it. Owning it
  is a requirement anyway, as user-authored content depends on the rule.
- Bad, because every mount needs a `<name>_data` column and a backfill: 1 for `Attachment`, 15 for `CustomStyle`, unless
  custom style assets are restructured first.
- Bad, because every `attachment.file.*` call site — and every spec that uploads files — changes (`local_file`, `download_url`,
  `stream_to`, `readable?`, `copy_to`, direct-upload services).
- Bad, because Shrine does not delete cached files after promotion. We need an S3 lifecycle rule on the cache prefix (a
  bucket change on the customer side) or an explicit delete after promotion.
- Bad, because mounts that replace a file in place (`CustomStyle`) must not promote and delete the previous file in separate
  jobs while keeping today's location scheme. A late delete removes the new file under the identical location. Either
  promote synchronously or add a random path segment for those mounts. `Attachment` is not affected: every upload is a new
  record with a new id.

### Confirmation

- A spec suite that reads backfilled records from both storage backends (S3 via a MinIO/Garage service in CI, local disk)
  and checks content digests against `attachments.digest`.
- The backfill migration is covered by a migration spec: for records created with CarrierWave 2 (all statuses, unicode
  and NFD file names, both mount types), the location in `file_data` equals the location CarrierWave 2 computes.
- After the migration, no references to `CarrierWave`, `carrierwave_direct` or fog remain for file storage. Enforced by
  removing the gems from the Gemfile.
- Code review: no `send` into Shrine internals; customizations go through plugins and public `Attacher`/`Storage` API only.

## Pros and Cons of the Options

### Upgrade to CarrierWave 3 (or 4)

No change in how files are mounted. Existing keys keep resolving because `Storage::Fog#retrieve!` still uses
`store_path(identifier)`, i.e. `store_dir` + column value (verified in the 3.1.4 source).

```ruby
class Attachment < ApplicationRecord
  mount_uploader :file, OpenProject::Configuration.file_uploader # unchanged
end

class FogFileUploader < CarrierWave::Uploader::Base
  storage :fog

  def store_dir
    "uploads/#{model.class.to_s.underscore}/#{mounted_as}/#{model.id}" # key still derived at runtime
  end
end
```

- Good, because existing S3 and local-disk files keep working with no migration at all.
- Good, because it is the smallest change in the short term.
- Neutral, because the default `sanitize_regexp` is unchanged in 3.x. The private `sanitize` only adds `name.scrub` for
  invalid UTF-8.
- Bad, because the key is still derived at runtime. The lock-in that makes this upgrade hard stays in place.
- Bad, because all our overrides of internals (`send(:sanitize)`, `cache!`/`move_to_cache`, cache-dir layout, fog streaming)
  are carried forward.
- Bad, because files are now stored in `after_save` instead of `after_commit` (#2546). `CustomStyles::SeedRemoteAssetJob`
  and `FinishDirectUploadService` are written around today's timing.
- Bad, because filename deduplication (#1855) changes stored names on replacement (`name(2).ext`).
- Bad, because 3.x has no direct-upload support in core. `carrierwave_direct` is abandoned and overrides methods that CW3
  changed (`filename`, `key`, `full_filename`, `persisted?`). We could replace it with about 30 lines on `aws-sdk-s3`'s
  presigned POST, but finishing would still download and re-upload the file.
- Bad, because 4.0 is already in RC, so we would repeat this upgrade soon. 4.0 adds a native `#direct_upload` (presigned PUT
  into the cache plus a server-side copy on store). It requires the cache to live in S3 (we force `cache_storage = :file`),
  and a presigned PUT cannot enforce a size limit the way today's POST policy does (`content-length-range`).
- Bad, because S3 access stays on fog. The only native `aws-sdk-s3` adapter (`carrierwave-aws`) has low activity and does
  not support CarrierWave 4.

### Migrate to Shrine

Existing files are adopted by backfilling `file_data` with the location CarrierWave computes today. Nothing is copied,
and the backfill runs as plain SQL inside the migration:

```ruby
# Migration, same release that switches to Shrine:
execute <<~SQL.squish
  UPDATE attachments
  SET file_data = jsonb_build_object(
    'id', 'attachment/file/' || id || '/' || file,
    'storage', 'store',
    'metadata', jsonb_build_object('filename', filename, 'size', filesize, 'mime_type', content_type)
  )
  WHERE file IS NOT NULL
    AND status <> 1 -- prepared: the object is still at the direct-upload staging key
SQL

# Storage setup: same layout as today on both backends
Shrine.storages = {
  cache: Shrine::Storage::S3.new(prefix: "uploads/cache", **s3_options),
  store: Shrine::Storage::S3.new(prefix: "uploads", **s3_options) # key = "uploads/" + id
}
# or, for local disk:
#   store: Shrine::Storage::FileSystem.new(OpenProject::Configuration.attachments_storage_path)

class AttachmentUploader < Shrine
  plugin :activerecord

  # Same layout as CarrierWave's store_dir today: uploads/attachment/file/<id>/<sanitized name>
  def generate_location(io, record:, name:, **)
    "attachment/#{name}/#{record.id}/#{OpenProject::FileNameSanitizer.call(io.original_filename)}"
  end
end

class Attachment < ApplicationRecord
  include AttachmentUploader::Attachment(:file)
end
```

- Good, because existing files on S3 **and** local disk are read at their current locations after a DB-only backfill. For
  S3, the key is `[*prefix, id].join("/")`. For local disk, `FileSystem#path(id)` is `directory.join(id)`, with no extra directories in between.
- Good, because the full location is persisted per record. Changing `generate_location` later never affects existing
  records.
- Good, because the backfill needs no download: metadata comes from existing columns (`filesize`, `content_type`,
  `filename`).
- Good, because promotion from cache to store between S3 storages with the same credentials is a server-side `copy_object`
  (multipart copy above 100 MB). This replaces today's download and re-upload.
- Good, because direct uploads can use a presigned POST policy (S3-enforced `content-length-range`), a presigned PUT, or
  multipart uploads via Uppy.
- Good, because it uses `aws-sdk-s3` natively and is actively maintained (3.12.1 from 2026-12-06, CI on Ruby 3.3/3.4/4.0,
  dev dependency `activerecord ~> 8.1`).
- Good, because there is an official CarrierWave migration guide. Its approach of pointing records at existing locations is
  the one we use; we skip its dual-write phase.
- Neutral, because we own the filename sanitizer. We need that anyway because of `AttachmentFilter` and the Jira importer.
- Bad, because each mount needs its own `_data` column and backfill (`CustomStyle` has 15).
- Good, because new files can keep today's location scheme. Old and new files share one layout, which keeps operations,
  backups and support simple.
- Bad, because replacing a file in place under an identical location needs care. `Attacher#finalize` runs `destroy_previous`
  before `promote_cached`, so synchronous replacement is safe. With promotion and deletion in separate jobs, a late delete
  removes the new file (reproduced in a spike). This only concerns mounts that replace files (`CustomStyle`). Attachments
  are never replaced in place.
- Bad, because cached files are not removed after promotion. This needs a lifecycle rule or an explicit delete.
- Bad, because it is a medium-sized migration: all `file` call sites, direct-upload services, specs and factories.

### Migrate to ActiveStorage

Existing S3 objects are adopted by inserting blob rows that carry the existing key:

```ruby
blob = ActiveStorage::Blob.create!(
  key: "uploads/attachment/file/#{attachment.id}/#{attachment.read_attribute(:file)}",
  filename: attachment.attributes["filename"],
  byte_size: attachment.filesize,
  content_type: attachment.content_type,
  checksum: Base64.strict_encode64([attachment.digest].pack("H*")), # hex MD5 -> base64
  metadata: { identified: true, analyzed: true }, # prevents analyze jobs from downloading every file
  service_name: "s3"
)
attachment.file.attach(blob)

class Attachment < ApplicationRecord
  has_one_attached :file
end
```

- Good, because it is part of Rails (8.1.4.1 is already in the bundle) and widely known.
- Good, because custom keys are accepted. `has_secure_token :key` only generates a key when none is set, and `S3Service`
  uses the key verbatim. Existing S3 objects work after a DB-only migration.
- Good, because direct uploads go via presigned PUT straight to the final key, with `content-length` and MD5 signed into the
  URL. No staging object, no re-upload.
- Good, because it uses `aws-sdk-s3` natively.
- Bad, because local disk does not fit. `DiskService#path_for` inserts two prefix directories taken from the key's first
  characters: `root/<key[0..1]>/<key[2..3]>/<key>`. A key `attachment/file/7/image.png` is looked up at
  `root/at/ta/attachment/file/7/image.png`, so existing files at `<attachments_storage_path>/attachment/file/<id>/<name>`
  are not found. The ways out are moving files (violates the hard constraint), a symlink trick, or a custom service
  overriding the private `folder_for` (violates the "no internals" driver). Local disk is the default for packaged and
  Docker installations.
- Bad, because every `Attachment` gets a blob and an attachment record behind it, in addition to our own domain record.
  `CustomStyle` would get 15 `has_one_attached`.
- Bad, because the stock `DirectUploadsController` always generates random keys. Keeping our key scheme for new files needs
  a custom controller (public API, but our code).
- Bad, because a wrong backfilled checksum only surfaces later as `IntegrityError` in `blob.open` (analyzers, variants), not
  on download.
- Bad, because `purge` deletes the object and `has_*_attached` defaults to `dependent: :purge_later`. Two services pointing
  at the same bucket could each hold a blob for the same key, and purging one deletes the other's object.

### Comparison

|                                                   | CarrierWave 3/4                                                  | Shrine                                  | ActiveStorage                                    |
| ------------------------------------------------- | ---------------------------------------------------------------- | --------------------------------------- | ------------------------------------------------ |
| Existing S3 objects stay in place                 | ✅ no migration                                                  | ✅ DB backfill of `file_data`           | ✅ DB backfill of blob + attachment rows         |
| Existing local-disk files stay in place           | ✅                                                               | ✅ reads `<root>/<id>` as is            | ❌ inserts two prefix directories (`<root>/at/ta/<key>`) |
| Full location persisted per record                | ❌ derived from `store_dir` at runtime                           | ✅                                      | ✅                                               |
| Internals we would still patch                    | same as today                                                    | none known                              | `DiskService#folder_for` for local disk          |
| Direct upload                                     | CW3: none in core; CW4 (RC): presigned PUT into an S3 cache      | presigned POST / PUT, multipart (Uppy)  | presigned PUT; custom controller for custom keys |
| Size limit enforced by storage service at upload  | ✅ CW3 with own POST policy; ❌ CW4 PUT                          | ✅ POST policy                          | ✅ `content-length` signed into PUT              |
| Direct upload promotion                           | CW3: download + re-upload; CW4: server-side copy                 | server-side copy                        | none needed (uploads to final key)               |
| S3 client                                         | fog                                                              | aws-sdk-s3                              | aws-sdk-s3                                       |
| Domain model impact                               | none                                                             | +1 column per mount                     | blob + attachment rows behind every record       |
| Migration effort                                  | low (repeats with 4.0)                                           | medium                                  | high                                             |

## More Information

### Verification

All findings were verified against a local Garage (S3-compatible) instance from `docker/dev/garage/docker-compose.yml` and
against local disk storage, using Shrine 3.12.1, ActiveStorage 8.1.4.1 and the CarrierWave 3.1.4 and 4.0.0.rc sources.

| Check                                                                                                                                                       | Result                                                                                                                                                                 |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Read all existing S3 attachments through `Shrine::Storage::S3(prefix: "uploads")`, with `file_data` built only from DB columns                              | every object found; MD5 matches `attachments.digest`; Shrine's key equals CarrierWave's `file.path` for every record, including unicode and NFD-normalized names       |
| Create an attachment with `LocalFileUploader`, read it through `Shrine::Storage::FileSystem.new(attachments_storage_path)`                                   | identical path, MD5 matches                                                                                                                                             |
| Replace a file under an identical location: synchronous `finalize`                                                                                          | new content survives                                                                                                                                                    |
| Same, with promotion first and delayed deletion of the previous file (backgrounding)                                                                       | new file deleted                                                                                                                                                        |
| Shrine promotion from S3 cache to S3 store                                                                                                                  | `copy_object` (server-side); cached object stays behind                                                                                                                 |
| Upload a filename in NFD form through CarrierWave                                                                                                           | NFD bytes stored in column and key; a lookup with the NFC form of the key does not find the object                                                                      |
| ActiveStorage `DiskService#path_for`                                                                                                                        | `root/<key[0..1]>/<key[2..3]>/<key>` (`disk_service.rb:114`, `:195`)                                                                                                     |

S3 keys are byte-exact and nothing normalizes unicode. The backfill must therefore copy the `file` column verbatim: no
`unicode_normalize`, no re-sanitizing.

### Follow-up decisions

These do not change the choice of library, but must be settled before implementation:

- **CustomStyle:** add 15 `_data` columns, or first restructure custom style assets into their own model with a single
  attachment.
- **Replacing CustomStyle assets:** new files keep today's location scheme (`uploads/<model>/<mount>/<id>/<name>`). For
  mounts that replace files in place, decide between synchronous promotion and a random path segment for new files.
- **Direct uploads:** keep a POST policy (closest to today, S3-enforced size limit), or move to presigned PUT/multipart via
  Uppy.
- **Cache cleanup:** S3 lifecycle rule on the cache prefix (a customer-side bucket change) vs. explicit deletion after
  promotion.
- **Uploads in flight during the upgrade:** attachments in `prepared` status have their object at the staging key
  `uploads/direct_uploads/attachment/<id>/<name>`. Either backfill them as cached files pointing at that key, or let them
  expire as abandoned uploads. Check whether the Jira import statuses (`import_prepared`, `import_failed`) have a stored
  object at all.

### Possible future change: spreading files over prefix directories

On local disk, every attachment gets its own directory directly below `attachment/file/`. On large installations, that one
directory holds one subdirectory per attachment. Spreading files over intermediate directories derived from the key keeps
directory sizes bounded and is friendlier to backup and sync tooling:

```text
attachment/file/1234567/image.png      # today
attachment/file/a3/f9/1234567/image.png  # spread, e.g. by a hash of the id
```

This is not part of this decision, and only matters for local disk. On S3, keys are not directories, so spreading brings
no benefit there. How each option would support it:

- **CarrierWave:** possible via `store_dir`, but only for all records at once, because the location is derived at runtime.
  Changing `store_dir` would make every existing file unreachable unless all files are moved.
- **Shrine:** no built-in option. The default location is a flat random hex id, and the `pretty_location` plugin produces
  `model/id/attachment/…`. Spreading is a small change in our own `generate_location` (public API). Because the location
  is stored per record, it applies to new files only: existing files stay where they are, and the directory tree is
  mixed old/new from then on.
- **ActiveStorage:** built into `DiskService` (`<root>/<key[0..1]>/<key[2..3]>/<key>`), always on and not configurable.
  This is exactly what prevents it from reading today's files in place.

### References

- Shrine: [Migrating from CarrierWave](https://shrinerb.com/docs/carrierwave),
  [S3 storage](https://shrinerb.com/docs/storage/s3), [direct uploads to S3](https://shrinerb.com/docs/direct-s3)
- CarrierWave: [3.x-stable CHANGELOG](https://github.com/carrierwaveuploader/carrierwave/blob/3.x-stable/CHANGELOG.md),
  [`#direct_upload` in 4.0](https://github.com/carrierwaveuploader/carrierwave/commit/1677465d2e2e9834afc4728cf35c2c18e8570db2)
- carrierwave_direct: [last commit, June 2021](https://github.com/dwilkie/carrierwave_direct/commits/master)
- Rails: [Active Storage overview](https://guides.rubyonrails.org/active_storage_overview.html)

//-- copyright
// OpenProject is an open source project management software.
// Copyright (C) the OpenProject GmbH
//
// This program is free software; you can redistribute it and/or
// modify it under the terms of the GNU General Public License version 3.
//
// OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
// Copyright (C) 2006-2013 Jean-Philippe Lang
// Copyright (C) 2010-2013 the ChiliProject Team
//
// This program is free software; you can redistribute it and/or
// modify it under the terms of the GNU General Public License
// as published by the Free Software Foundation; either version 2
// of the License, or (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.gnu.org/licenses/>.
//
// See COPYRIGHT and LICENSE files for more details.
//++

import { ContentLoaderModule } from '@ngneat/content-loader';
import { FileDirectoryFillIconComponent } from '@openproject/octicons-angular';
import { OpContentLoaderComponent } from 'core-app/shared/components/op-content-loader/op-content-loader.component';
import { CommonModule } from '@angular/common';
import { TestBed } from '@angular/core/testing';
import { within } from '@testing-library/dom';
import { onTestFinished } from 'vitest';
import { page } from 'vitest/browser';
import { Subject } from 'rxjs';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { TimezoneService } from 'core-app/core/datetime/timezone.service';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { StorageFilesResourceService } from 'core-app/core/state/storage-files/storage-files.service';
import { FileLinksResourceService } from 'core-app/core/state/file-links/file-links.service';
import { IStorageFile } from 'core-app/core/state/storage-files/storage-file.model';
import { OpModalLocalsToken } from 'core-app/shared/components/modal/modal.service';
import { IconModule } from 'core-app/shared/components/icon/icon.module';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { SpotCheckboxComponent } from 'core-app/spot/components/checkbox/checkbox.component';
import { SpotTooltipComponent } from 'core-app/spot/components/tooltip/tooltip.component';
import { SpotBreadcrumbsComponent } from 'core-app/spot/components/breadcrumbs/breadcrumbs.component';
import { FilePickerModalComponent } from '../file-picker-modal/file-picker-modal.component';
import { LocationPickerModalComponent } from '../location-picker-modal/location-picker-modal.component';
import { LoadingFileListComponent } from '../loading-file-list/loading-file-list.component';
import { StorageFileListItemComponent } from '../storage-file-list-item/storage-file-list-item.component';
import { SortFilesPipe } from '../pipes/sort-files.pipe';
import { NoResultsComponent } from 'core-app/shared/components/blankslate/no-results.component';

describe('Storage picker template contracts', () => {
  const directory:IStorageFile = {
    id: 'folder-42', name: 'Folder', location: '/folder',
    mimeType: 'application/x-op-directory', permissions: ['readable', 'writeable'],
  };

  function setup<T extends FilePickerModalComponent|LocationPickerModalComponent>(component:new () => T, selectAll = false, messages:Record<string, string> = {}) {
    const files = new Subject<{ parent:IStorageFile; ancestors:IStorageFile[]; files:IStorageFile[] }>();
    const close = vi.fn();
    const reset = vi.fn();
    TestBed.configureTestingModule({
      imports: [CommonModule, IconModule, ContentLoaderModule, FileDirectoryFillIconComponent, NoResultsComponent],
      declarations: [OpContentLoaderComponent, FilePickerModalComponent, LocationPickerModalComponent, LoadingFileListComponent,
        StorageFileListItemComponent, SpotCheckboxComponent, SpotTooltipComponent, SpotBreadcrumbsComponent],
      providers: [
        { provide: I18nService, useValue: { t: (key:string) => messages[key] ?? key } },
        { provide: TimezoneService, useValue: {} },
        { provide: ConfigurationService, useValue: { activeFeatureFlags: selectAll ? ['storageFilePickingSelectAll'] : [] } },
        { provide: ToastService, useValue: {} },
        { provide: FileLinksResourceService, useValue: {} },
        { provide: SortFilesPipe, useValue: { transform: (values:IStorageFile[]) => values } },
        { provide: StorageFilesResourceService, useValue: { files: () => files, reset } },
        { provide: OpModalLocalsToken, useValue: {
          service: { close }, fileLinks: [], projectFolderMode: 'inactive',
          storage: { name: 'Storage', _links: { type: { href: 'urn:openproject:nextcloud' }, self: { href: '/storages/1' } } },
        } },
      ],
    });
    const fixture = TestBed.createComponent(component);
    fixture.detectChanges();
    return { fixture, files, close, reset, host: fixture.nativeElement as HTMLElement };
  }

  for (const component of [FilePickerModalComponent, LocationPickerModalComponent]) {
    it(`renders loading, empty and unavailable states in ${component.name}`, () => {
      const { fixture, files, host } = setup<FilePickerModalComponent|LocationPickerModalComponent>(component);
      expect(host.querySelector('op-loading-file-list')).not.toBeNull();
      files.next({ parent: directory, ancestors: [], files: [] });
      fixture.detectChanges();
      expect(host.querySelector('op-loading-file-list')).toBeNull();
      expect(host.textContent).toContain('js.storages.files.empty_folder');
      files.error(new Error('unavailable'));
      fixture.detectChanges();
      expect(host.textContent).toContain('js.storages.no_connection');
    });

    it(`preserves directory identity and navigation in ${component.name}`, () => {
      const { fixture, files, host, reset } = setup<FilePickerModalComponent|LocationPickerModalComponent>(component);
      files.next({ parent: directory, ancestors: [], files: [directory] });
      fixture.detectChanges();
      const item = host.querySelector('[op-storage-file-list-item]');
      files.next({ parent: directory, ancestors: [], files: [{ ...directory, name: 'Renamed folder' }] });
      fixture.detectChanges();
      expect(host.querySelector('[op-storage-file-list-item]')).toBe(item);
      expect(host.textContent).toContain('Renamed folder');
      host.querySelector<HTMLButtonElement>('[data-test-selector="op-files-picker-modal--list-item-caret"]')!.click();
      fixture.detectChanges();
      expect(host.querySelector('op-loading-file-list')).not.toBeNull();
      fixture.destroy();
      expect(reset).toHaveBeenCalledExactlyOnceWith();
    });

    it(`keeps the empty-folder status mounted across loading and folder changes without moving focus in ${component.name}`, () => {
      const { fixture, files, host } = setup<FilePickerModalComponent|LocationPickerModalComponent>(component, true);
      const view = within(host);
      const status = view.getByRole('status');
      const action = view.getByRole('button', {
        name: component === FilePickerModalComponent ? 'js.storages.file_links.select_all' : 'js.button_cancel',
      });
      action.focus();

      expect(status).toHaveAttribute('aria-live', 'polite');
      expect(status).toBeEmptyDOMElement();

      for (let cycle = 0; cycle < 2; cycle += 1) {
        files.next({ parent: directory, ancestors: [], files: [] });
        fixture.detectChanges();

        expect(view.getByRole('status')).toBe(status);
        expect(status).toHaveTextContent('js.storages.files.empty_folder');
        expect(status.querySelector('svg')).toHaveAttribute('aria-hidden', 'true');
        expect(action).toHaveFocus();

        files.next({ parent: directory, ancestors: [], files: [directory] });
        fixture.detectChanges();

        expect(status).toBeEmptyDOMElement();
        expect(status).not.toHaveClass('op-file-picker--info');
        expect(status).not.toContainElement(within(view.getByRole('list')).getByText('Folder'));
        expect(getComputedStyle(status).margin).toBe('0px');
        expect(action).toHaveFocus();

        fixture.componentInstance.loading$.next('loading');
        fixture.detectChanges();

        expect(view.getByRole('status')).toBe(status);
        expect(status).toBeEmptyDOMElement();
        expect(host.querySelector('op-loading-file-list')).not.toBeNull();
        expect(action).toHaveFocus();
      }

      files.error(new Error('unavailable'));
      fixture.detectChanges();

      expect(view.getByRole('status')).toBe(status);
      expect(status).toBeEmptyDOMElement();
      expect(host).toHaveTextContent('js.storages.no_connection');
      expect(action).toHaveFocus();
    });

    it.each([1280, 390])(`keeps the Blankslate readable and contained in ${component.name} at %ipx`, async (width) => {
      const { innerWidth, innerHeight } = window;
      onTestFinished(() => page.viewport(innerWidth, innerHeight));
      await page.viewport(width, 844);
      const { fixture, files, host } = setup<FilePickerModalComponent|LocationPickerModalComponent>(component, false, {
        'js.storages.files.empty_folder': 'This folder is empty.',
        'js.storages.files.empty_folder_location_hint': 'Click the button below to upload the file to this location.',
      });
      files.next({ parent: directory, ancestors: [], files: [] });
      fixture.detectChanges();
      await fixture.whenStable();

      const status = within(host).getByRole('status');
      const heading = within(status).getByRole('heading', { level: 3, name: 'This folder is empty.' });
      const content = host.querySelector('.op-file-picker--modal-body')!;
      const blankslate = status.querySelector('op-no-results')!;
      const contentRect = content.getBoundingClientRect();
      const statusRect = status.getBoundingClientRect();
      const blankslateRect = blankslate.getBoundingClientRect();
      const textRects = [heading, ...status.querySelectorAll('blankslate-description')]
        .map((element) => element.getBoundingClientRect());

      expect(status.querySelector('svg')).toHaveClass('octicon-file-directory-fill');
      expect(statusRect.width).toBeGreaterThan(contentRect.width / 2);
      expect(blankslateRect.width).toBeCloseTo(statusRect.width);
      expect(textRects[0].height).toBeLessThan(100);
      for (const rect of textRects) {
        expect(rect.width).toBeGreaterThan(contentRect.width / 2);
        expect(rect.left).toBeGreaterThanOrEqual(contentRect.left);
        expect(rect.right).toBeLessThanOrEqual(contentRect.right);
        expect(rect.top).toBeGreaterThanOrEqual(contentRect.top);
        expect(rect.bottom).toBeLessThanOrEqual(contentRect.bottom);
      }
    });
  }

  it('keeps location confirmation disabled until a writeable directory is loaded', () => {
    const { fixture, files, host, close } = setup(LocationPickerModalComponent);
    const confirm = host.querySelector<HTMLButtonElement>('[data-test-selector="op-files-picker-modal--confirm"]')!;
    expect(confirm.disabled).toBe(true);
    files.next({ parent: { ...directory, permissions: ['readable'] }, ancestors: [], files: [] });
    fixture.detectChanges();
    expect(confirm.disabled).toBe(true);
    expect(host.querySelector('blankslate-description')).toHaveTextContent('js.storages.files.empty_folder_location_hint');
    files.next({ parent: directory, ancestors: [], files: [] });
    fixture.detectChanges();
    expect(confirm.disabled).toBe(false);
    confirm.click();
    expect(fixture.componentInstance.submitted).toBe(true);
    expect(fixture.componentInstance.location).toBe(directory);
    expect(close).toHaveBeenCalledExactlyOnceWith();
  });
});

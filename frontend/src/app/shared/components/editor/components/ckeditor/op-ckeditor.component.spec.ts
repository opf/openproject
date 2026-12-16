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

import { TestBed } from '@angular/core/testing';
import { vi } from 'vitest';
import { waitFor } from '@testing-library/dom';
import { ToastService } from 'core-app/shared/components/toaster/toast.service';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { ConfigurationService } from 'core-app/core/config/configuration.service';
import { CKEditorSetupService } from './ckeditor-setup.service';
import { CodeMirrorLoaderService } from './codemirror-loader.service';
import { OpCkeditorComponent } from './op-ckeditor.component';
import type { ICKEditorInstance } from './ckeditor.types';

describe('OpCkeditorComponent', () => {
  let component:OpCkeditorComponent;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      declarations: [OpCkeditorComponent],
      providers: [
        { provide: ToastService, useValue: {} },
        { provide: I18nService, useValue: { t: (key:string) => key } },
        { provide: ConfigurationService, useValue: {} },
        { provide: CKEditorSetupService, useValue: {} },
        { provide: CodeMirrorLoaderService, useValue: {} },
      ],
    })
      .overrideComponent(OpCkeditorComponent, { set: { template: '' } })
      .compileComponents();

    vi.spyOn(OpCkeditorComponent.prototype, 'ngOnInit').mockImplementation(() => undefined);
    component = TestBed.createComponent(OpCkeditorComponent).componentInstance;
  });

  afterEach(() => vi.restoreAllMocks());

  it('handles a rejected editor destruction', async () => {
    const error = new Error('Destruction failed');
    component.ckEditorInstance = {
      destroy: vi.fn().mockRejectedValueOnce(error).mockResolvedValue(undefined),
    } as unknown as ICKEditorInstance;
    const log = vi.spyOn(console, 'error').mockImplementation(() => undefined);

    component.ngOnDestroy();

    await waitFor(() => expect(log).toHaveBeenCalledWith('Failed to destroy CKEditor instance:', error));
  });

  it('can be destroyed before an editor is created', () => {
    const log = vi.spyOn(console, 'error').mockImplementation(() => undefined);

    component.ngOnDestroy();

    expect(log).not.toHaveBeenCalled();
  });

  it('requests untrimmed editor data', () => {
    const getData = vi.fn().mockReturnValue(' ');
    component.ckEditorInstance = { getData, destroy: vi.fn().mockResolvedValue(undefined) } as unknown as ICKEditorInstance;

    expect(component.getRawData()).toBe(' ');
    expect(getData).toHaveBeenCalledWith({ trim: 'none' });
  });

  it('can leave the source mode before the source editor refreshes', async () => {
    vi.useFakeTimers();
    const codeMirror = { on: vi.fn(), refresh: vi.fn(), getValue: vi.fn().mockReturnValue('text') };
    const loader = TestBed.inject(CodeMirrorLoaderService);
    loader.ensureModeLoaded = vi.fn().mockResolvedValue(true);
    loader.loadCore = vi.fn().mockResolvedValue(() => codeMirror);
    component.ckEditorInstance = {
      getData: vi.fn().mockReturnValue('text'),
      setData: vi.fn(),
      destroy: vi.fn().mockResolvedValue(undefined),
    } as unknown as ICKEditorInstance;
    const sourceMode = component as unknown as { enableManualMode():void, disableManualMode():void };

    sourceMode.enableManualMode();
    await vi.waitFor(() => expect(component.manualMode).toBe(true));
    sourceMode.disableManualMode();

    expect(() => vi.advanceTimersByTime(100)).not.toThrow();
    vi.useRealTimers();
  });
});

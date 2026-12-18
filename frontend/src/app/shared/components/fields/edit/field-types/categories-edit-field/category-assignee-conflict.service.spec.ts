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

import { of } from 'rxjs';
import {
  CATEGORY_ASSIGNEE_CONFLICT_DIALOG_ID,
  CategoryAssigneeConflictService,
} from './category-assignee-conflict.service';

describe('CategoryAssigneeConflictService', () => {
  let get:ReturnType<typeof vi.fn>;
  let requestStream:ReturnType<typeof vi.fn>;
  let service:CategoryAssigneeConflictService;

  afterEach(() => { document.getElementById(CATEGORY_ASSIGNEE_CONFLICT_DIALOG_ID)?.remove(); });

  const mountDialog = () => {
    const dialog = document.createElement('dialog');
    dialog.id = CATEGORY_ASSIGNEE_CONFLICT_DIALOG_ID;
    document.body.append(dialog);
  };

  beforeEach(() => {
    get = vi.fn(() => of({ resolution: 'ask', assignee: null }));
    requestStream = vi.fn(() => {
      mountDialog();
      return Promise.resolve({ html: '', headers: new Headers() });
    });
    service = Object.create(CategoryAssigneeConflictService.prototype) as CategoryAssigneeConflictService;
    Object.assign(service, {
      http: { get },
      pathHelper: { projectPath: (id:string) => `/projects/${id}`, api: { v3: { apiV3Base: '/api/v3' } } },
      turboRequests: { requestStream },
      queue: Promise.resolve(),
    });
  });

  const flush = () => new Promise((resolve) => { setTimeout(resolve, 0); });

  const closeEvent = (id:string) => new CustomEvent('dialog:close', { detail: { dialog: { id }, submitted: false } });

  it('returns the assignee the server decides on without asking', async () => {
    get.mockReturnValue(of({ resolution: 'assign', assignee: { id: '3', name: 'Ann', href: '/api/v3/users/3' } }));

    await expect(service.resolve('p', ['1'], null)).resolves.toEqual({
      action: 'assign',
      assignee: { id: '3', name: 'Ann', href: '/api/v3/users/3' },
    });
    expect(requestStream).not.toHaveBeenCalled();
  });

  it('settles with the assignee chosen in the dialog and stops listening', async () => {
    const outcome = service.resolve('p', ['1', '2'], null);
    await flush();

    document.dispatchEvent(new CustomEvent('op:category-assignee-conflict:resolved', {
      detail: { action: 'assign', assigneeId: '7', assigneeName: 'Bob' },
    }));

    await expect(outcome).resolves.toEqual({
      action: 'assign',
      assignee: { id: '7', name: 'Bob', href: '/api/v3/users/7' },
    });
  });

  it('settles as keep when the dialog closes without a resolved event', async () => {
    const outcome = service.resolve('p', ['1', '2'], '5');
    await flush();

    document.dispatchEvent(closeEvent('some-other-dialog'));
    document.dispatchEvent(closeEvent(CATEGORY_ASSIGNEE_CONFLICT_DIALOG_ID));

    await expect(outcome).resolves.toEqual({ action: 'keep' });
  });

  it('settles as keep when the dialog never appears', async () => {
    vi.useFakeTimers();
    requestStream.mockReturnValue(Promise.resolve({ html: '', headers: new Headers() }));
    const outcome = service.resolve('p', ['1', '2'], null);
    await vi.advanceTimersByTimeAsync(5000);
    vi.useRealTimers();

    await expect(outcome).resolves.toEqual({ action: 'keep' });
  });

  it('settles as keep when the mounted dialog disappears without any event', async () => {
    const outcome = service.resolve('p', ['1', '2'], null);
    await flush();

    document.getElementById(CATEGORY_ASSIGNEE_CONFLICT_DIALOG_ID)!.remove();

    await expect(outcome).resolves.toEqual({ action: 'keep' });
  });

  it('keeps no timer running once the dialog mounted and the user answered', async () => {
    vi.useFakeTimers();
    requestStream.mockReturnValue(Promise.resolve({ html: '', headers: new Headers() }));
    const outcome = service.resolve('p', ['1', '2'], null);
    await vi.advanceTimersByTimeAsync(0);
    expect(vi.getTimerCount()).toBe(1);

    mountDialog();
    await vi.advanceTimersByTimeAsync(0);
    expect(vi.getTimerCount()).toBe(0);

    document.dispatchEvent(new CustomEvent('op:category-assignee-conflict:resolved', { detail: { action: 'keep' } }));
    await expect(outcome).resolves.toEqual({ action: 'keep' });
    vi.useRealTimers();
  });

  it('removes a leftover dialog before asking and waits for its own answer', async () => {
    mountDialog();
    const orphanDisconnect = new MutationObserver(() => {
      orphanDisconnect.disconnect();
      document.dispatchEvent(new CustomEvent('op:category-assignee-conflict:resolved', { detail: { action: 'keep' } }));
    });
    orphanDisconnect.observe(document.body, { childList: true });

    const outcome = service.resolve('p', ['1', '2'], null);
    const settled = vi.fn();
    void outcome.then(settled);
    await flush();
    await flush();

    expect(requestStream).toHaveBeenCalledTimes(1);
    expect(settled).not.toHaveBeenCalled();

    document.dispatchEvent(new CustomEvent('op:category-assignee-conflict:resolved', {
      detail: { action: 'assign', assigneeId: '4', assigneeName: 'Di' },
    }));
    await expect(outcome).resolves.toMatchObject({ action: 'assign', assignee: { id: '4' } });
  });

  it('starts no observer or timer when the answer arrived before the stream request resolved', async () => {
    vi.useFakeTimers();
    let finishRequest:() => void = () => undefined;
    requestStream.mockReturnValue(new Promise((resolve) => {
      finishRequest = () => resolve({ html: '', headers: new Headers() });
    }));
    const observe = vi.spyOn(MutationObserver.prototype, 'observe');

    const outcome = service.resolve('p', ['1', '2'], null);
    await vi.advanceTimersByTimeAsync(0);
    document.dispatchEvent(new CustomEvent('op:category-assignee-conflict:resolved', { detail: { action: 'keep' } }));
    await expect(outcome).resolves.toEqual({ action: 'keep' });

    finishRequest();
    await vi.advanceTimersByTimeAsync(0);

    expect(observe).not.toHaveBeenCalled();
    expect(vi.getTimerCount()).toBe(0);
    vi.useRealTimers();
    observe.mockRestore();
  });

  it('runs overlapping resolutions one after another', async () => {
    const first = service.resolve('p', ['1', '2'], null);
    const second = service.resolve('p', ['3', '4'], null);
    await flush();

    expect(requestStream).toHaveBeenCalledTimes(1);

    document.dispatchEvent(new CustomEvent('op:category-assignee-conflict:resolved', { detail: { action: 'keep' } }));
    await expect(first).resolves.toEqual({ action: 'keep' });
    await flush();

    expect(requestStream).toHaveBeenCalledTimes(2);

    document.dispatchEvent(new CustomEvent('op:category-assignee-conflict:resolved', {
      detail: { action: 'assign', assigneeId: '9', assigneeName: 'Cy' },
    }));
    await expect(second).resolves.toMatchObject({ action: 'assign', assignee: { id: '9' } });
  });

  it('rejects a failing resolution without blocking the next one', async () => {
    requestStream.mockReturnValueOnce(Promise.reject(new Error('boom')));
    const failing = service.resolve('p', ['1', '2'], null);
    const next = service.resolve('p', ['1'], null);
    get.mockReturnValueOnce(of({ resolution: 'ask', assignee: null })).mockReturnValueOnce(of({ resolution: 'none', assignee: null }));

    await expect(failing).rejects.toThrow('boom');
    await expect(next).resolves.toEqual({ action: 'none' });
  });
});

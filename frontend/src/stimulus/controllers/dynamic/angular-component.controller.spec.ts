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

import { waitFor } from '@testing-library/dom';
import { vi, type Mock } from 'vitest';
import {
  setupStimulusTest, type StimulusTestContext, stubPendingPluginContext, stubPluginContext,
} from 'core-stimulus/test-helpers';
import type AngularComponentControllerType from './angular-component.controller';

describe('Angular component controller', () => {
  let ctx:StimulusTestContext;
  let AngularComponentController:typeof AngularComponentControllerType;
  let registerIfKnown:Mock;

  beforeAll(async () => {
    ({ default: AngularComponentController } = await import('./angular-component.controller'));
  });

  beforeEach(async () => {
    registerIfKnown = vi.fn();
    stubPluginContext({ services: { customElementRegistry: { registerIfKnown } } });

    ctx = await setupStimulusTest({
      controllers: { 'angular-component': AngularComponentController },
    });
  });

  afterEach(() => {
    ctx.dispose();
    vi.restoreAllMocks();
  });

  it('asks Angular to register the tag it is attached to', async () => {
    await ctx.mount('<opce-example-component data-controller="angular-component"></opce-example-component>');

    await waitFor(() => {
      expect(registerIfKnown).toHaveBeenCalledWith('opce-example-component');
    });
  });

  it('does nothing once disconnected before the plugin context resolves', async () => {
    const resolveContext = stubPendingPluginContext();

    await ctx.mount('<opce-example-component data-controller="angular-component"></opce-example-component>');
    const element = ctx.container.querySelector('opce-example-component')!;
    element.remove();
    await ctx.nextFrame();

    resolveContext({ services: { customElementRegistry: { registerIfKnown } } });
    await ctx.nextFrame();

    expect(registerIfKnown).not.toHaveBeenCalled();
  });
});

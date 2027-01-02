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

import { ApplicationRef, Injector } from '@angular/core';
import { createCustomElement } from '@angular/elements';
import { TestBed } from '@angular/core/testing';
import { vi, type Mock } from 'vitest';
import { setupStimulusTest, type StimulusTestContext } from 'core-stimulus/test-helpers';
import { withAttributeInputs } from 'core-turbo/openproject-custom-element';
import { I18nService } from 'core-app/core/i18n/i18n.service';
import { PathHelperService } from 'core-app/core/path-helper/path-helper.service';
import { ApiV3Service } from 'core-app/core/apiv3/api-v3.service';
import { TimezoneService } from 'core-app/core/datetime/timezone.service';
import { PrincipalsResourceService } from 'core-app/core/state/principals/principals.service';
import { OpPrincipalComponent } from 'core-app/shared/components/principal/principal.component';
import { PrincipalRendererService } from 'core-app/shared/components/principal/principal-renderer.service';
import AvatarSettingsController from './settings.controller';

describe('AvatarSettingsController text validation', () => {
  let ctx:StimulusTestContext;
  let input:HTMLInputElement;

  beforeEach(async () => {
    ctx = await setupStimulusTest({ controllers: { 'avatars--settings': AvatarSettingsController } });
    await ctx.mount(`
      <div data-controller="avatars--settings"
           data-avatars--settings-max-length-value="2"
           data-avatars--settings-text-length-error-value="Enter up to two characters."
           data-avatars--settings-text-invalid-error-value="Use only visible characters.">
        <input type="radio" value="initials" checked data-avatars--settings-target="type">
        <input aria-label="Avatar text" data-avatars--settings-target="text"
               data-action="input->avatars--settings#update compositionend->avatars--settings#update">
        <input data-avatars--settings-target="color">
        <button data-avatars--settings-target="submit">Save</button>
      </div>
    `);
    input = ctx.screen.getByRole('textbox', { name: 'Avatar text' });
  });

  afterEach(() => ctx?.dispose());

  it.each(['本田', 'OP', '👩🏽‍💻🇯🇵', 'e\u0301x'])('accepts %s', (text) => {
    input.value = text;
    input.dispatchEvent(new InputEvent('input', { bubbles: true }));

    expect(input.validity.valid).toBe(true);
  });

  it('rejects more than two visible characters', () => {
    input.value = '本田技';
    input.dispatchEvent(new InputEvent('input', { bubbles: true }));

    expect(input.validationMessage).toBe('Enter up to two characters.');
  });

  it.each(['\u00A0山田\u3000', '\uFEFFOP '])('trims Unicode spaces around %j like the server', (text) => {
    input.value = text;
    input.dispatchEvent(new InputEvent('input', { bubbles: true }));

    expect(input.validity.valid).toBe(true);
  });

  it.each(['\u200B\u200B', 'A\u202E', 'x\u007F', `a${'\u0301'.repeat(5)}`])('rejects invisible characters in %j', (text) => {
    input.value = text;
    input.dispatchEvent(new InputEvent('input', { bubbles: true }));

    expect(input.validationMessage).toBe('Use only visible characters.');
  });

  it('validates the committed text after Japanese input composition', () => {
    input.value = 'honda';
    input.dispatchEvent(new InputEvent('input', { bubbles: true, isComposing: true }));
    expect(input.validity.valid).toBe(true);

    input.value = '本田';
    input.dispatchEvent(new CompositionEvent('compositionend', { bubbles: true, data: '本田' }));
    expect(input.validity.valid).toBe(true);

    input.value = '本田技';
    input.dispatchEvent(new InputEvent('input', { bubbles: true, isComposing: true }));
    expect(input.validity.valid).toBe(true);

    input.dispatchEvent(new CompositionEvent('compositionend', { bubbles: true, data: '本田技' }));
    expect(input.validity.customError).toBe(true);
  });
});

describe('AvatarSettingsController preview', () => {
  let ctx:StimulusTestContext;
  let render:Mock<PrincipalRendererService['render']>;

  const stabilize = () => TestBed.inject(ApplicationRef).whenStable();
  const renderedImageUrl = () => render.mock.lastCall?.[3]?.imageUrl;

  beforeEach(async () => {
    render = vi.fn();
    TestBed.configureTestingModule({
      providers: [
        { provide: I18nService, useValue: {} },
        { provide: PathHelperService, useValue: {} },
        { provide: ApiV3Service, useValue: {} },
        { provide: TimezoneService, useValue: {} },
        { provide: PrincipalsResourceService, useValue: {} },
        { provide: PrincipalRendererService, useValue: { render } },
      ],
    });
    customElements.define(
      'opce-principal',
      withAttributeInputs(createCustomElement(OpPrincipalComponent, { injector: TestBed.inject(Injector) })),
    );

    ctx = await setupStimulusTest({ controllers: { 'avatars--settings': AvatarSettingsController } });
    await ctx.mount(`
      <div data-controller="avatars--settings"
           data-avatars--settings-initials-value="AN"
           data-avatars--settings-color-value="#336699"
           data-avatars--settings-gravatar-value="https://gravatar.example/ann.png"
           data-avatars--settings-svg-template-value='<svg xmlns="http://www.w3.org/2000/svg"><rect/><text/></svg>'
           data-avatars--settings-max-length-value="2">
        <input type="radio" name="type" value="initials" checked aria-label="Initials"
               data-avatars--settings-target="type" data-action="avatars--settings#update">
        <input type="radio" name="type" value="gravatar" aria-label="Gravatar"
               data-avatars--settings-target="type" data-action="avatars--settings#update">
        <input data-avatars--settings-target="text">
        <input data-avatars--settings-target="color">
        <button data-avatars--settings-target="submit">Save</button>
        <div data-avatars--settings-target="preview">
          <opce-principal principal='{"name":"Ann","href":"/api/v3/users/1","id":1}' link="false"
                          avatar-image-url="/avatars/ann.png"></opce-principal>
        </div>
      </div>
    `);
    await stabilize();
  });

  afterEach(() => ctx?.dispose());

  it('keeps the edited image when the preview is re-inserted after Angular Elements destroyed it', async () => {
    ctx.screen.getByRole('radio', { name: 'Gravatar' }).click();
    await stabilize();
    expect(renderedImageUrl()).toBe('https://gravatar.example/ann.png');

    const preview = ctx.container.querySelector('opce-principal')!;
    const row = preview.parentElement!;
    preview.remove();
    await new Promise((resolve) => { setTimeout(resolve, 20); });
    render.mockClear();
    row.append(preview);
    await stabilize();

    expect(renderedImageUrl()).toBe('https://gravatar.example/ann.png');
  });
});

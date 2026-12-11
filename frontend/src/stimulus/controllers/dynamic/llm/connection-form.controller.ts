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

import { Controller } from '@hotwired/stimulus';

// Saving the connection contacts the LLM server, which can take seconds. This
// gives the administrator feedback while that happens, and keeps the typed API
// key out of Turbo's page cache.
export default class extends Controller {
  static targets = ['submitButton', 'progressBanner', 'secretInput', 'saveUnverified', 'unverifiedWarning'];
  static values = { validateLabel: String };

  declare readonly submitButtonTargets:HTMLButtonElement[];
  declare readonly progressBannerTarget:HTMLElement;
  declare readonly secretInputTargets:HTMLInputElement[];
  declare readonly saveUnverifiedTargets:HTMLInputElement[];
  declare readonly unverifiedWarningTargets:HTMLElement[];
  declare readonly validateLabelValue:string;

  connect():void {
    this.element.addEventListener('submit', this.showProgress);
    this.element.addEventListener('turbo:submit-end', this.hideProgress);
    this.element.addEventListener('input', this.requireValidation);
    document.addEventListener('turbo:before-cache', this.clearSecrets);
  }

  disconnect():void {
    this.element.removeEventListener('submit', this.showProgress);
    this.element.removeEventListener('turbo:submit-end', this.hideProgress);
    this.element.removeEventListener('input', this.requireValidation);
    document.removeEventListener('turbo:before-cache', this.clearSecrets);
  }

  // Turbo caches the rendered page for the back button. Without this the typed
  // API key would be restored into the DOM on navigating back. The rendered
  // value comes back instead of nothing: an emptied field removes a stored key.
  private clearSecrets = ():void => {
    this.secretInputTargets.forEach((input:HTMLInputElement) => {
      input.value = input.defaultValue;
    });
  };

  private showProgress = ():void => {
    this.progressBannerTarget.hidden = false;

    // aria-disabled rather than disabled: disabling a button while it holds
    // focus moves focus to <body>, silently dropping keyboard users to the top
    // of the page. It also keeps the button in the submitted form data.
    this.submitButtonTargets.forEach((button:HTMLButtonElement) => {
      button.setAttribute('aria-disabled', 'true');
    });
  };

  private hideProgress = ():void => {
    this.progressBannerTarget.hidden = true;

    this.submitButtonTargets.forEach((button:HTMLButtonElement) => {
      button.removeAttribute('aria-disabled');
    });
  };

  // "Save anyway" holds for the values the server has seen, not for new ones.
  private requireValidation = ():void => {
    const flags = this.saveUnverifiedTargets.filter((input:HTMLInputElement) => input.value === '1');
    if (flags.length === 0) {
      return;
    }

    flags.forEach((input:HTMLInputElement) => {
      input.value = '0';
    });
    this.unverifiedWarningTargets.forEach((banner:HTMLElement) => banner.remove());
    this.submitButtonTargets.forEach((button:HTMLButtonElement) => {
      const label = button.querySelector('.Button-label') ?? button;
      label.textContent = this.validateLabelValue;
    });
  };
}

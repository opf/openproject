import { beforeAll, afterAll, beforeEach } from 'vitest';
import { page } from 'vitest/browser';
import { worker } from './mocks/browser';
import { initializeOpBlockNoteExtensions } from '../lib';
import { clearWorkPackageCache } from '../lib/services/workPackageLoader';
import { clearProjectCache } from '../lib/services/projectLoader';
import * as createWorkPackageChoice from '../lib/components/CreateWorkPackage/lastChoice';
import { projectAttributes } from '../lib/components/Attribute/Project/source';
import { workPackageAttributes } from '../lib/components/Attribute/WorkPackage/source';
import { clearPickerCache } from '../lib/components/Shared/usePickerOptions';
import { clearNonWorkingDays } from '../lib/components/CreateWorkPackage/nonWorkingDays';
import { clearDateTimeSettings } from '../lib/services/dateTimeSettings';
import { whenCreateWorkPackagePermissionKnown } from '../lib/services/openProjectApi/workPackageCreation';
import { DESKTOP } from './helpers/createWorkPackageHelpers';

beforeEach(async () => {
  await page.viewport(DESKTOP.width, DESKTOP.height);
  clearWorkPackageCache();
  clearProjectCache();
  createWorkPackageChoice.forgetChoice();
  workPackageAttributes.choices.forget();
  projectAttributes.choices.forget();
  clearPickerCache();
  clearDateTimeSettings();
  clearNonWorkingDays();
});

beforeAll(async () => {
  await worker.start({ onUnhandledFrame: 'bypass' });
  initializeOpBlockNoteExtensions({ baseUrl: 'http://localhost:3000', locale: 'en' });
  await whenCreateWorkPackagePermissionKnown();
});

afterAll(() => {
  worker.stop();
});
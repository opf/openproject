import type { WorkPackage } from '../../../openProjectTypes';
import { fetchWorkPackage, isWorkPackageIdentifier, searchWorkPackages } from '../../../services/openProjectApi/workPackages';
import { cachedWorkPackageSchema, loadWorkPackage } from '../../../services/workPackageLoader';
import { createMacroTarget } from '../Shared/macroTarget';
import { workPackageAttributes } from './source';

export const workPackageMacroTarget = createMacroTarget(workPackageAttributes, async (reference) => {
  const id = await workPackageIdOf(reference);
  if (id === undefined) return null;

  const workPackage = await loadWorkPackage(id);
  return { resource: workPackage, schema: cachedWorkPackageSchema(workPackage) };
});

async function workPackageIdOf(reference:string):Promise<number | undefined> {
  if (/^\d+$/.test(reference)) return Number(reference);
  if (isWorkPackageIdentifier(reference)) return (await fetchWorkPackage(reference)).id;

  return bySubject(await searchWorkPackages(reference), reference)?.id;
}

// The typeahead also matches parts of a subject, so an exact subject wins.
function bySubject(workPackages:WorkPackage[], subject:string):WorkPackage | undefined {
  const wanted = subject.trim().toLowerCase();
  return workPackages.find((workPackage) => workPackage.subject.trim().toLowerCase() === wanted)
    ?? workPackages[0];
}

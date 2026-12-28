import { loadProject } from '../../../services/projectLoader';
import { createMacroTarget } from '../Shared/macroTarget';
import { projectAttributes } from './source';

export const projectMacroTarget = createMacroTarget(projectAttributes, async (reference) => {
  const { project, schema } = await loadProject(reference);
  return { resource: project, schema };
});

import { useLoadedResource } from '../../../hooks/useLoadedResource';
import type { Project } from '../../../openProjectTypes';
import { linkToProject } from '../../../services/openProjectApi/projects';
import { cachedProject, loadProject } from '../../../services/projectLoader';
import { createDocumentMemory } from '../../../utils/documentMemory';
import { BLOCK_PROJECT_ATTRIBUTE_TYPE, INLINE_PROJECT_ATTRIBUTE_TYPE } from '../../../utils/nodeTypes';
import { isPendingId } from '../../../utils/pending';
import { AttributeValue } from '../Shared/AttributeView';
import type { AttributeSource, LoadedResource } from '../Shared/source';
import type { AttributeReference } from '../Shared/types';
import { AttributeProjectPicker } from './AttributeProjectPicker';

interface ProjectAttributeNodeProps {
  projectId:string;
  identifier:string;
  attribute:string;
  display:string;
}

export function referenceOf({ projectId, identifier, attribute, display }:ProjectAttributeNodeProps):AttributeReference {
  return { id: projectId, displayId: identifier || projectId, attribute, display };
}

export function externalTextOf(props:ProjectAttributeNodeProps):string | null {
  const { id, displayId, attribute } = referenceOf(props);
  if (!id || isPendingId(id) || !attribute) return null;
  return `${displayId}: ${attribute}`;
}

const projectLoader = { cached: cachedProject, load: loadProject };

function useProjectResource(id:string | undefined):LoadedResource<Project> {
  const { loaded, loading, unauthorized, error, retry } = useLoadedResource(id, projectLoader);
  const missingId = id === '';

  return {
    resource: loaded?.project ?? null,
    schema: loaded?.schema,
    loading,
    unauthorized,
    error: !!error || missingId,
    retry,
  };
}

export const projectAttributes:AttributeSource<Project> = {
  inlineType: INLINE_PROJECT_ATTRIBUTE_TYPE,
  blockType: BLOCK_PROJECT_ATTRIBUTE_TYPE,
  texts: {
    dialogTitle: 'projectAttribute.dialog.title',
    picker: 'projectAttribute.dialog.project',
    pickFirst: 'projectAttribute.dialog.attributeDisabled',
    previewEmpty: 'projectAttribute.dialog.previewEmpty',
    menuAriaLabel: 'projectAttribute.options.menuAriaLabel',
    openAriaLabel: 'projectAttribute.options.openAriaLabel',
    removeAriaLabel: 'projectAttribute.options.removeAriaLabel',
    selectedDescription: 'projectAttribute.options.selectedDescription',
    selectedValueDescription: 'projectAttribute.options.selectedValueDescription',
    unauthorized: 'projectAttribute.unauthorized',
  },
  propsOf: ({ id, displayId, attribute, display }) => ({ projectId: id, identifier: displayId, attribute, display }),

  useResource: useProjectResource,
  idOf: (project) => ({ id: String(project.id), displayId: project.identifier }),
  formatId: (identifier) => identifier,
  spokenId: (_t, identifier) => identifier,
  titleOf: (project) => project.name,
  linkTo: linkToProject,

  Picker: AttributeProjectPicker,
  Value: AttributeValue,

  choices: createDocumentMemory(),
};

import { BLOCK_PROJECT_ATTRIBUTE_TYPE, INLINE_PROJECT_ATTRIBUTE_TYPE } from '../../../utils/nodeTypes';
import type { AttributeDisplay } from '../Shared/display';
import {
  computeAttributeExternalData,
  parseAttributeExternalHTML,
  type AttributeExternalData,
  type AttributeExternalFormat,
} from '../Shared/externalHtml';
import type { AttributeNodeKind } from '../Shared/types';

export interface ProjectAttributeProps {
  projectId?:string;
  identifier?:string;
  attribute?:string;
  display?:string;
}

const FORMAT:AttributeExternalFormat = {
  model: 'project',
  inlineType: INLINE_PROJECT_ATTRIBUTE_TYPE,
  blockType: BLOCK_PROJECT_ATTRIBUTE_TYPE,
  idAttribute: 'data-project-id',
  displayIdAttribute: 'data-identifier',
};

export function computeProjectAttributeExternalData(
  { projectId, identifier, ...reference }:ProjectAttributeProps,
  kind:AttributeNodeKind = 'inline',
):AttributeExternalData | null {
  return computeAttributeExternalData(FORMAT, { id: projectId, displayId: identifier, ...reference }, kind);
}

export function parseProjectAttributeExternalHTML(
  element:HTMLElement,
  kind:AttributeNodeKind = 'inline',
):(ProjectAttributeProps & { display:AttributeDisplay }) | undefined {
  const parsed = parseAttributeExternalHTML(FORMAT, element, kind);
  if (!parsed) return undefined;

  const { id, displayId, ...reference } = parsed;
  return { projectId: id, identifier: displayId, ...reference };
}

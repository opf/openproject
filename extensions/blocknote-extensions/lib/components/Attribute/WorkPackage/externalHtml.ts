import { BLOCK_WP_ATTRIBUTE_TYPE, INLINE_WP_ATTRIBUTE_TYPE } from '../../../utils/nodeTypes';
import type { AttributeDisplay } from '../Shared/display';
import {
  buildAttributeExternalDOM,
  computeAttributeExternalData,
  parseAttributeExternalHTML,
  type AttributeExternalData,
  type AttributeExternalFormat,
} from '../Shared/externalHtml';
import type { AttributeNodeKind } from '../Shared/types';

export interface WorkPackageAttributeProps {
  wpid?:string;
  displayId?:string;
  attribute?:string;
  display?:string;
}

const FORMAT:AttributeExternalFormat = {
  model: 'workPackage',
  inlineType: INLINE_WP_ATTRIBUTE_TYPE,
  blockType: BLOCK_WP_ATTRIBUTE_TYPE,
  idAttribute: 'data-wpid',
  displayIdAttribute: 'data-display-id',
};

export type WorkPackageAttributeExternalData = AttributeExternalData;

export const buildWorkPackageAttributeExternalDOM = buildAttributeExternalDOM;

export function computeWorkPackageAttributeExternalData(
  { wpid, ...reference }:WorkPackageAttributeProps,
  kind:AttributeNodeKind = 'inline',
):WorkPackageAttributeExternalData | null {
  return computeAttributeExternalData(FORMAT, { id: wpid, ...reference }, kind);
}

export function parseWorkPackageAttributeExternalHTML(
  element:HTMLElement,
  kind:AttributeNodeKind = 'inline',
):(WorkPackageAttributeProps & { display:AttributeDisplay }) | undefined {
  const parsed = parseAttributeExternalHTML(FORMAT, element, kind);
  if (!parsed) return undefined;

  const { id, ...reference } = parsed;
  return { wpid: id, ...reference };
}

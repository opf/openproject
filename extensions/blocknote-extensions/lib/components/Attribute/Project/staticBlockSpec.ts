import { createBlockSpec } from '@blocknote/core';
import { staticAttributeImplementation } from '../Shared/staticImplementation';
import { projectAttributeBlockConfig } from './blockConfig';
import { computeProjectAttributeExternalData, parseProjectAttributeExternalHTML } from './externalHtml';

export const openProjectProjectAttributeStaticBlockSpec = createBlockSpec(
  projectAttributeBlockConfig,
  staticAttributeImplementation({
    compute: computeProjectAttributeExternalData,
    parse: parseProjectAttributeExternalHTML,
  }, 'block'),
);

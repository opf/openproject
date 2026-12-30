import { createInlineContentSpec } from '@blocknote/core';
import { staticAttributeImplementation } from '../Shared/staticImplementation';
import { computeProjectAttributeExternalData, parseProjectAttributeExternalHTML } from './externalHtml';
import { projectAttributeInlineConfig } from './inlineConfig';

export const openProjectProjectAttributeStaticInlineSpec = createInlineContentSpec(
  projectAttributeInlineConfig,
  staticAttributeImplementation({
    compute: computeProjectAttributeExternalData,
    parse: parseProjectAttributeExternalHTML,
  }, 'inline'),
);

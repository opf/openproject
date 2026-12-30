import { createInlineContentSpec } from '@blocknote/core';
import { staticAttributeImplementation } from '../Shared/staticImplementation';
import { computeWorkPackageAttributeExternalData, parseWorkPackageAttributeExternalHTML } from './externalHtml';
import { attributeInlineConfig } from './inlineConfig';

export const openProjectWorkPackageAttributeStaticInlineSpec = createInlineContentSpec(
  attributeInlineConfig,
  staticAttributeImplementation({
    compute: computeWorkPackageAttributeExternalData,
    parse: parseWorkPackageAttributeExternalHTML,
  }, 'inline'),
);

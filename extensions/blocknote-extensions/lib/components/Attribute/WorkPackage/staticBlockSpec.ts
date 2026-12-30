import { createBlockSpec } from '@blocknote/core';
import { staticAttributeImplementation } from '../Shared/staticImplementation';
import { attributeBlockConfig } from './blockConfig';
import { computeWorkPackageAttributeExternalData, parseWorkPackageAttributeExternalHTML } from './externalHtml';

export const openProjectWorkPackageAttributeStaticBlockSpec = createBlockSpec(
  attributeBlockConfig,
  staticAttributeImplementation({
    compute: computeWorkPackageAttributeExternalData,
    parse: parseWorkPackageAttributeExternalHTML,
  }, 'block'),
);

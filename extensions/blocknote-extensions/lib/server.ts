// Server-safe surface of @openproject/blocknote-extensions.
//
// Importing from "@openproject/blocknote-extensions/server" gives consumers (e.g. a
// hocuspocus server using @blocknote/server-util) the pieces they need to
// reconstruct a BlockNote schema and run markdown export without dragging
// @blocknote/react / @blocknote/mantine into the Node import graph.
//
// The block config and the external-HTML helpers are the same ones the
// React variant uses, so client copy-to-clipboard and server save-as-markdown
// produce byte-identical HTML (and therefore byte-identical markdown).

export { blockConfig } from './components/WorkPackage/Block/blockConfig';
export { openProjectWorkPackageStaticBlockSpec } from './components/WorkPackage/Block/staticSpec';
export {
  buildWorkPackageBlockExternalDOM,
  computeWorkPackageBlockExternalData,
  parseWorkPackageBlockExternalHTML,
} from './components/WorkPackage/Block/externalHtml';
export type {
  WorkPackageBlockExternalData,
  WorkPackageBlockProps,
} from './components/WorkPackage/Block/externalHtml';

export { inlineConfig } from './components/WorkPackage/Inline/inlineConfig';
export { openProjectWorkPackageStaticInlineSpec } from './components/WorkPackage/Inline/staticSpec';
export {
  buildWorkPackageInlineExternalDOM,
  computeWorkPackageInlineExternalData,
  parseWorkPackageInlineExternalHTML,
} from './components/WorkPackage/Inline/externalHtml';
export type {
  WorkPackageInlineExternalData,
  WorkPackageInlineProps,
} from './components/WorkPackage/Inline/externalHtml';

export { attributeInlineConfig } from './components/Attribute/WorkPackage/inlineConfig';
export { openProjectWorkPackageAttributeStaticInlineSpec } from './components/Attribute/WorkPackage/staticSpec';
export { attributeBlockConfig } from './components/Attribute/WorkPackage/blockConfig';
export { openProjectWorkPackageAttributeStaticBlockSpec } from './components/Attribute/WorkPackage/staticBlockSpec';
export {
  buildWorkPackageAttributeExternalDOM,
  computeWorkPackageAttributeExternalData,
  parseWorkPackageAttributeExternalHTML,
} from './components/Attribute/WorkPackage/externalHtml';
export type {
  WorkPackageAttributeExternalData,
  WorkPackageAttributeProps,
} from './components/Attribute/WorkPackage/externalHtml';

export { projectAttributeInlineConfig } from './components/Attribute/Project/inlineConfig';
export { openProjectProjectAttributeStaticInlineSpec } from './components/Attribute/Project/staticSpec';
export { projectAttributeBlockConfig } from './components/Attribute/Project/blockConfig';
export { openProjectProjectAttributeStaticBlockSpec } from './components/Attribute/Project/staticBlockSpec';

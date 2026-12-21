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

export { attributeInlineConfig } from './components/WorkPackageAttribute/inlineConfig';
export { openProjectWorkPackageAttributeStaticInlineSpec } from './components/WorkPackageAttribute/staticSpec';
export { attributeBlockConfig } from './components/WorkPackageAttribute/blockConfig';
export { openProjectWorkPackageAttributeStaticBlockSpec } from './components/WorkPackageAttribute/staticBlockSpec';
export {
  buildWorkPackageAttributeExternalDOM,
  computeWorkPackageAttributeExternalData,
  parseWorkPackageAttributeExternalHTML,
} from './components/WorkPackageAttribute/externalHtml';
export type {
  WorkPackageAttributeExternalData,
  WorkPackageAttributeProps,
} from './components/WorkPackageAttribute/externalHtml';

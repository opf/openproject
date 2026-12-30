import { createReactBlockSpec } from '@blocknote/react';
import { BlockAttribute } from '../Block/BlockAttribute';
import { projectAttributeBlockConfig } from './blockConfig';
import { computeProjectAttributeExternalData, parseProjectAttributeExternalHTML } from './externalHtml';
import { projectAttributes, referenceOf } from './source';
import { PasteAttributeMacrosExtension } from '../../../plugins/pasteAttributeMacrosExtension';

export const openProjectProjectAttributeBlockSpec = createReactBlockSpec(
  projectAttributeBlockConfig,
  {
    render: ({ block, editor }) => (
      <BlockAttribute
        source={projectAttributes}
        blockId={block.id}
        reference={referenceOf(block.props)}
        editor={editor}
        onDisplayChange={(display) => editor.updateBlock(block, { props: { display } })}
      />
    ),

    toExternalHTML: ({ block }) => {
      const data = computeProjectAttributeExternalData(block.props, 'block');
      if (!data) return <></>;
      return <div {...data.attrs}><p>{data.text}</p></div>;
    },

    parse: (element) => parseProjectAttributeExternalHTML(element, 'block'),
  },

  [PasteAttributeMacrosExtension]
);

import { createReactBlockSpec } from '@blocknote/react';
import { attributeBlockConfig } from './blockConfig';
import { BlockAttribute } from '../Block/BlockAttribute';
import { attributePropsOf } from '../Shared/types';
import {
  computeWorkPackageAttributeExternalData,
  parseWorkPackageAttributeExternalHTML,
} from '../Shared/externalHtml';
import { PasteWorkPackageAttributeExtension } from '../../../plugins/pasteWorkPackageAttributeExtension';

export const openProjectWorkPackageAttributeBlockSpec = createReactBlockSpec(
  attributeBlockConfig,
  {
    render: ({ block, editor }) => (
      <BlockAttribute
        blockId={block.id}
        content={attributePropsOf(block.props)}
        editor={editor}
        onDisplayChange={(display) => editor.updateBlock(block, { props: { display } })}
      />
    ),

    toExternalHTML: ({ block }) => {
      const data = computeWorkPackageAttributeExternalData(block.props, 'block');
      if (!data) return <></>;
      return <div {...data.attrs}><p>{data.text}</p></div>;
    },

    parse: (element) => parseWorkPackageAttributeExternalHTML(element, 'block'),
  },

  [PasteWorkPackageAttributeExtension]
);

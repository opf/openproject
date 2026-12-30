import { createReactBlockSpec } from '@blocknote/react';
import { BlockAttribute } from '../Block/BlockAttribute';
import { projectAttributeBlockConfig } from './blockConfig';
import { externalTextOf, projectAttributes, referenceOf } from './source';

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
      const text = externalTextOf(block.props);
      return text ? <p>{text}</p> : <></>;
    },
  }
);

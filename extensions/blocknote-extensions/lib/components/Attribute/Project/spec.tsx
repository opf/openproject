import { createReactInlineContentSpec } from '@blocknote/react';
import { isPendingId } from '../../../utils/pending';
import { InlineAttribute } from '../Inline/InlineAttribute';
import { projectAttributeInlineConfig } from './inlineConfig';
import { projectAttributes, referenceOf } from './source';

export const openProjectProjectAttributeInlineSpec = createReactInlineContentSpec(
  projectAttributeInlineConfig,
  {
    render: ({ inlineContent, contentRef, editor, updateInlineContent }) => (
      <InlineAttribute
        source={projectAttributes}
        reference={referenceOf(inlineContent.props)}
        editor={editor}
        contentRef={contentRef}
        onDisplayChange={(display) => updateInlineContent({
          type: projectAttributeInlineConfig.type,
          props: { ...inlineContent.props, display },
        })}
      />
    ),

    toExternalHTML: ({ inlineContent }) => {
      const { id, displayId, attribute } = referenceOf(inlineContent.props);
      if (isPendingId(id)) return <></>;
      return <span>{`${displayId}: ${attribute}`}</span>;
    },

    meta: {
      draggable: true,
    },
  }
);

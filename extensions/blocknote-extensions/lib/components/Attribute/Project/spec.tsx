import { createReactInlineContentSpec } from '@blocknote/react';
import { InlineAttribute } from '../Inline/InlineAttribute';
import { projectAttributeInlineConfig } from './inlineConfig';
import { externalTextOf, projectAttributes, referenceOf } from './source';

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
      const text = externalTextOf(inlineContent.props);
      return text ? <span>{text}</span> : <></>;
    },

    meta: {
      draggable: true,
    },
  }
);

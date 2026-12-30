import { createReactInlineContentSpec } from '@blocknote/react';
import { InlineAttribute } from '../Inline/InlineAttribute';
import { computeProjectAttributeExternalData, parseProjectAttributeExternalHTML } from './externalHtml';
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
      const data = computeProjectAttributeExternalData(inlineContent.props);
      if (!data) return <></>;
      return <span>{data.text}</span>;
    },

    parse: (element) => parseProjectAttributeExternalHTML(element),

    meta: {
      draggable: true,
    },
  }
);

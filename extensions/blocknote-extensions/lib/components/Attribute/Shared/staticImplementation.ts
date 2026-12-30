import { buildAttributeExternalDOM, type AttributeExternalData } from './externalHtml';
import type { AttributeNodeKind } from './types';

interface ExternalHtml<Props, Parsed> {
  compute:(props:Props, kind:AttributeNodeKind) => AttributeExternalData | null;
  parse:(element:HTMLElement, kind:AttributeNodeKind) => Parsed | undefined;
}

export function staticAttributeImplementation<Props, Parsed>(
  { compute, parse }:ExternalHtml<Props, Parsed>,
  kind:AttributeNodeKind,
) {
  const domOf = (props:Props) => {
    const data = compute(props, kind);
    return data ? buildAttributeExternalDOM(data, document) : undefined;
  };

  return {
    render: ({ props }:{ props:Props }) => (
      { dom: domOf(props) ?? document.createElement(kind === 'block' ? 'div' : 'span') }
    ),

    toExternalHTML: ({ props }:{ props:Props }) => {
      const dom = domOf(props);
      return dom && { dom };
    },

    parse: (element:HTMLElement) => parse(element, kind),
  };
}

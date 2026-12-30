// Shared by copy-to-clipboard and the server-side markdown export. The text
// is the same attribute macro OpenProject renders for attributes inserted
// with CKEditor.

import { isPendingId } from '../../../utils/pending';
import { normalizeDisplay } from './display';
import type { AttributeChoice, AttributeNodeKind, AttributeReference, MacroModel } from './types';

export interface AttributeExternalFormat {
  model:MacroModel;
  inlineType:string;
  blockType:string;
  // Named like the props, as BlockNote derives the attributes of inline content from those.
  idAttribute:string;
  displayIdAttribute:string;
}

export interface AttributeExternalData {
  tag:'span' | 'div';
  attrs:Record<string, string>;
  text:string;
}

// Long text attributes are blocks, everything else sits inline. A block wraps
// its macro in a paragraph, so the markdown export keeps it apart from its
// neighbors while the paragraph parser leaves the block itself alone.
const NODES = {
  inline: { tag: 'span', marker: 'data-inline-content-type', type: 'inlineType' },
  block: { tag: 'div', marker: 'data-block-content-type', type: 'blockType' },
} as const;

// The macro syntax only accepts these characters inside quotes.
function macroId(id:string):string {
  return /[\s:"]/.test(id) ? `"${id}"` : id;
}

function attributeMacro(model:MacroModel, kind:'Label' | 'Value', reference:string, attribute:string):string {
  return `${model}${kind}:${macroId(reference)}:"${attribute}"`;
}

export function computeAttributeExternalData(
  format:AttributeExternalFormat,
  reference:Partial<AttributeReference>,
  kind:AttributeNodeKind,
):AttributeExternalData | null {
  const { id, attribute } = reference;
  if (!id || isPendingId(id) || !attribute) return null;
  // eslint-disable-next-line @typescript-eslint/prefer-nullish-coalescing
  const displayId = reference.displayId || id;
  const display = normalizeDisplay(reference.display);
  const label = attributeMacro(format.model, 'Label', displayId, attribute);
  const value = attributeMacro(format.model, 'Value', displayId, attribute);
  const text = display === 'label' ? label : display === 'value' ? value : `${label}: ${value}`;
  const node = NODES[kind];
  return {
    tag: node.tag,
    attrs: {
      [node.marker]: format[node.type],
      [format.idAttribute]: id,
      [format.displayIdAttribute]: displayId,
      'data-attribute': attribute,
      'data-display': display,
    },
    text,
  };
}

export function buildAttributeExternalDOM(data:AttributeExternalData, doc:Document):HTMLElement {
  const element = doc.createElement(data.tag);
  for (const [name, value] of Object.entries(data.attrs)) {
    element.setAttribute(name, value);
  }
  if (data.tag === 'div') {
    element.appendChild(doc.createElement('p')).textContent = data.text;
  } else {
    element.textContent = data.text;
  }
  return element;
}

export function parseAttributeExternalHTML(
  format:AttributeExternalFormat,
  element:HTMLElement,
  kind:AttributeNodeKind,
):AttributeChoice | undefined {
  const node = NODES[kind];
  if (element.getAttribute(node.marker) !== format[node.type]) return undefined;
  return {
    id: element.getAttribute(format.idAttribute) ?? '',
    displayId: element.getAttribute(format.displayIdAttribute) ?? '',
    attribute: element.getAttribute('data-attribute') ?? '',
    display: normalizeDisplay(element.getAttribute('data-display') ?? undefined),
  };
}

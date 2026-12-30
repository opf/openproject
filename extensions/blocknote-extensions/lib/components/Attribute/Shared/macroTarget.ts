import { findAttribute, type AttributeSchema } from './attributes';
import type { AttributeMacro } from './macros';
import type { AttributeSource } from './source';
import type { AttributeNodeKind, AttributeReference, AttributeResource } from './types';

export interface ResolvedReference extends Omit<AttributeReference, 'display'> {
  kind:AttributeNodeKind;
}

/** The nodes that pasted macros of one kind of resource turn into. */
export interface MacroTarget extends Pick<AttributeSource, 'inlineType' | 'blockType' | 'propsOf'> {
  // Null when the resource is not visible or has no such attribute.
  resolve:(macro:AttributeMacro) => Promise<ResolvedReference | null>;
}

interface LoadedReference<Resource> { resource:Resource; schema:AttributeSchema | undefined }

export function createMacroTarget<Resource extends AttributeResource>(
  { inlineType, blockType, propsOf, idOf, keyAliases }:AttributeSource<Resource>,
  load:(reference:string) => Promise<LoadedReference<Resource> | null>,
):MacroTarget {
  return {
    inlineType,
    blockType,
    propsOf,
    resolve: async ({ reference, attribute }) => {
      try {
        const loaded = await load(reference);
        const found = loaded?.schema && findAttribute(loaded.schema, attribute, keyAliases);
        if (!found) return null;

        return { ...idOf(loaded.resource), attribute: found.reference, kind: found.block ? 'block' : 'inline' };
      }
      catch {
        return null;
      }
    },
  };
}

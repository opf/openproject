import type { Attribute } from './attributes';
import type { AttributeDisplay } from './display';

export interface AttributeReference {
  id:string;
  displayId:string;
  attribute:string;
  display:string;
}

export interface AttributeChoice extends AttributeReference {
  display:AttributeDisplay;
}

export type AttributeNodeKind = 'inline' | 'block';

/** What the attribute macros call the kind of resource. */
export type MacroModel = 'workPackage' | 'project';

export interface AttributeResource {
  _links?:object | null;
}

export interface ReadyAttribute<Resource extends AttributeResource = AttributeResource> {
  state:'ready';
  resource:Resource;
  attribute:Attribute;
  value:string;
}

export interface UnresolvedAttribute {
  state:'loading' | 'unauthorized' | 'error' | 'missing';
}

export type ResolvedAttribute<Resource extends AttributeResource = AttributeResource> =
  | UnresolvedAttribute
  | ReadyAttribute<Resource>;

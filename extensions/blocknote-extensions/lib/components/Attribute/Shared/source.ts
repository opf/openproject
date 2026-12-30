import type { ComponentType } from 'react';
import type { TFunction } from 'i18next';
import type { DocumentMemory } from '../../../utils/documentMemory';
import type { AttributeKeyAliases, AttributeSchema } from './attributes';
import type { AttributeChoice, AttributeReference, AttributeResource, ReadyAttribute } from './types';

export interface LoadedResource<Resource extends AttributeResource> {
  resource:Resource | null;
  schema:AttributeSchema | undefined;
  loading:boolean;
  unauthorized:boolean;
  error:boolean;
  retry:() => void;
}

export interface ResourcePickerProps<Resource extends AttributeResource> {
  id:string;
  label:string;
  selected?:Resource | null;
  autoFocus?:boolean;
  onPick:(resource:Resource) => void;
  onDeselect:() => void;
}

/** The i18n keys of the texts that name the resource. Texts every attribute shares are under workPackageAttribute. */
export interface AttributeTexts {
  dialogTitle:string;
  picker:string;
  pickFirst:string;
  previewEmpty:string;
  menuAriaLabel:string;
  openAriaLabel:string;
  removeAriaLabel:string;
  selectedDescription:string;
  selectedValueDescription:string;
  unauthorized:string;
}

/**
 * What tells the attributes of one kind of resource apart: how the resource is loaded,
 * picked and named, and how its nodes are stored. Inline and block attributes, their
 * dialog and their options work the same for every source.
 */
export interface AttributeSource<Resource extends AttributeResource = AttributeResource> {
  inlineType:string;
  blockType:string;
  texts:AttributeTexts;
  keyAliases?:AttributeKeyAliases;
  /** The props a node of this source stores for an attribute. */
  propsOf:(reference:AttributeReference) => Record<string, string>;

  useResource:(id:string | undefined) => LoadedResource<Resource>;
  idOf:(resource:Resource) => { id:string; displayId:string };
  formatId:(displayId:string) => string;
  spokenId:(t:TFunction, displayId:string) => string;
  titleOf:(resource:Resource) => string;
  linkTo:(displayId:string) => string;

  Picker:ComponentType<ResourcePickerProps<Resource>>;
  /** Shows the value of a ready attribute; a source may show some attributes in their own way. */
  Value:ComponentType<{ resolved:ReadyAttribute<Resource> }>;

  /** What was inserted last, to prefill the next dialog with. */
  choices:DocumentMemory<AttributeChoice>;
}

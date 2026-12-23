import type { TFunction } from 'i18next';
import type { AttributeSource, AttributeTexts } from './source';
import type { AttributeReference, AttributeResource, ResolvedAttribute, UnresolvedAttribute } from './types';

export function unresolvedAttributeText(
  t:TFunction,
  texts:AttributeTexts,
  resolved:UnresolvedAttribute,
  reference:string,
):string {
  if (resolved.state === 'loading') return `${reference}…`;
  if (resolved.state === 'missing') return t('workPackageAttribute.missing', { attribute: reference });
  return t(resolved.state === 'unauthorized' ? texts.unauthorized : 'unavailableWorkPackage.error.short_message');
}

export function attributeIdentity<Resource extends AttributeResource>(
  source:AttributeSource<Resource>,
  resolved:ResolvedAttribute<Resource>,
  { displayId, attribute }:AttributeReference,
) {
  return resolved.state === 'ready'
    ? { displayId: source.idOf(resolved.resource).displayId, attributeName: resolved.attribute.label }
    : { displayId, attributeName: attribute };
}

export function attributeTitle<Resource extends AttributeResource>(
  source:AttributeSource<Resource>,
  resolved:ResolvedAttribute<Resource>,
  { displayId }:AttributeReference,
):string {
  return resolved.state === 'ready' ? source.titleOf(resolved.resource) : source.formatId(displayId);
}

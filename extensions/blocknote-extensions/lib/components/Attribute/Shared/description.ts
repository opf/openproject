import type { TFunction } from 'i18next';
import { normalizeDisplay } from './display';
import { attributeIdentity, unresolvedAttributeText } from './identity';
import type { AttributeSource, AttributeTexts } from './source';
import type { AttributeReference, AttributeResource, ResolvedAttribute } from './types';

// A long text is read where it stands, too long to be announced.
function shownText(
  t:TFunction,
  texts:AttributeTexts,
  resolved:ResolvedAttribute,
  { attribute, display }:AttributeReference,
):string | undefined {
  if (resolved.state !== 'ready') return unresolvedAttributeText(t, texts, resolved, attribute);
  if (resolved.attribute.block || normalizeDisplay(display) === 'label') return undefined;
  return resolved.value;
}

// Nothing is announced while loading, so the attribute is not announced twice.
export function describeAttribute<Resource extends AttributeResource>(
  t:TFunction,
  source:AttributeSource<Resource>,
  resolved:ResolvedAttribute<Resource>,
  reference:AttributeReference,
):string | undefined {
  if (resolved.state === 'loading') return undefined;

  const { displayId, attributeName } = attributeIdentity(source, resolved, reference);
  const subject = { attribute: attributeName, id: source.spokenId(t, displayId) };
  const value = shownText(t, source.texts, resolved, reference);

  return value === undefined
    ? t(source.texts.selectedDescription, subject)
    : t(source.texts.selectedValueDescription, { ...subject, value });
}

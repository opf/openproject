import { useMemo } from 'react';
import { useTranslation } from 'react-i18next';
import { useLinkedCollection } from '../../../hooks/useLinkedCollection';
import { languageDateTimeSettings, useDateTimeSettings } from '../../../services/dateTimeSettings';
import {
  findAttribute,
  formatAttributeValue,
  linkedCollectionHref,
  usesDateTimeSettings,
  type Attribute,
  type FormatOptions,
} from './attributes';
import { normalizeDisplay } from './display';
import type { AttributeSource } from './source';
import type { AttributeReference, AttributeResource, ResolvedAttribute } from './types';

export type FormattedValue = { state:'ready'; value:string } | { state:'loading' | 'error' };

function useAttributeFormatOptions(attribute:Attribute | undefined):FormatOptions | null {
  const { t, i18n } = useTranslation();
  const needsUserSettings = !!attribute && usesDateTimeSettings(attribute);
  const userSettings = useDateTimeSettings(needsUserSettings);

  return useMemo(() => {
    const dateTimeSettings = needsUserSettings ? userSettings : languageDateTimeSettings(i18n.language);
    return dateTimeSettings && {
      ...dateTimeSettings,
      yes: t('workPackageAttribute.yes'),
      no: t('workPackageAttribute.no'),
      days: (count:number) => t('workPackageAttribute.days', { count }),
    };
  }, [t, i18n.language, needsUserSettings, userSettings]);
}

export function useAttributeValue(
  resource:AttributeResource | null | undefined,
  attribute:Attribute | undefined,
  display:string | undefined,
):FormattedValue {
  const formatOptions = useAttributeFormatOptions(attribute);
  const showsValue = normalizeDisplay(display) !== 'label';
  const linkedHref = showsValue && resource && attribute ? linkedCollectionHref(resource, attribute) : undefined;
  const linked = useLinkedCollection(linkedHref);
  const linkedElements = linked.state === 'ready' ? linked.elements : undefined;

  return useMemo(() => {
    if (linked.state === 'error') return { state: 'error' };
    if (!resource || !attribute || !formatOptions || linked.state === 'loading') return { state: 'loading' };

    return { state: 'ready', value: formatAttributeValue(resource, attribute, formatOptions, linkedElements) };
  }, [resource, attribute, formatOptions, linked.state, linkedElements]);
}

export function useAttribute<Resource extends AttributeResource>(
  source:AttributeSource<Resource>,
  { id, attribute: reference, display }:AttributeReference,
):ResolvedAttribute<Resource> {
  const { resource, schema, loading, unauthorized, error } = source.useResource(id);
  const attribute = useMemo(
    () => (schema ? findAttribute(schema, reference, source.keyAliases) : undefined),
    [schema, reference, source.keyAliases],
  );
  const value = useAttributeValue(resource, attribute, display);

  return useMemo(() => {
    if (unauthorized) return { state: 'unauthorized' };

    if (error) return { state: 'error' };

    if (loading || !resource) return { state: 'loading' };

    if (!schema) return { state: 'error' };

    if (!attribute) return { state: 'missing' };

    if (value.state !== 'ready') return { state: value.state };

    return { state: 'ready', resource, attribute, value: value.value };
  }, [unauthorized, error, loading, resource, schema, attribute, value]);
}

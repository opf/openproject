import { useMemo } from 'react';
import { useTranslation } from 'react-i18next';
import { useLinkedCollection } from '../../../hooks/useLinkedCollection';
import { useWorkPackage } from '../../../hooks/useWorkPackage';
import type { WorkPackage } from '../../../openProjectTypes';
import { languageDateTimeSettings, useDateTimeSettings } from '../../../services/dateTimeSettings';
import { cachedWorkPackageSchema } from '../../../services/workPackageLoader';
import {
  findAttribute,
  formatAttributeValue,
  linkedCollectionHref,
  usesDateTimeSettings,
  type FormatOptions,
  type WorkPackageAttribute,
} from '../Shared/attributes';
import { normalizeDisplay } from '../Shared/display';

export interface ReadyAttribute {
  state:'ready';
  workPackage:WorkPackage;
  attribute:WorkPackageAttribute;
  value:string;
}

export interface UnresolvedAttribute {
  state:'loading' | 'unauthorized' | 'error' | 'missing';
}

export type ResolvedAttribute = UnresolvedAttribute | ReadyAttribute;

export type AttributeValue = { state:'ready'; value:string } | { state:'loading' | 'error' };

function useAttributeFormatOptions(attribute:WorkPackageAttribute | undefined):FormatOptions | null {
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
  workPackage:WorkPackage | null | undefined,
  attribute:WorkPackageAttribute | undefined,
  display:string | undefined,
):AttributeValue {
  const formatOptions = useAttributeFormatOptions(attribute);
  const showsValue = normalizeDisplay(display) !== 'label';
  const linkedHref = showsValue && workPackage && attribute ? linkedCollectionHref(workPackage, attribute) : undefined;
  const linked = useLinkedCollection(linkedHref);
  const linkedElements = linked.state === 'ready' ? linked.elements : undefined;

  return useMemo(() => {
    if (linked.state === 'error') return { state: 'error' };
    if (!workPackage || !attribute || !formatOptions || linked.state === 'loading') return { state: 'loading' };

    return { state: 'ready', value: formatAttributeValue(workPackage, attribute, formatOptions, linkedElements) };
  }, [workPackage, attribute, formatOptions, linked.state, linkedElements]);
}

export function useWorkPackageAttribute(wpid:string, reference:string, display:string | undefined):ResolvedAttribute {
  const numericId = /^\d+$/.test(wpid) ? Number(wpid) : undefined;
  const { workPackage, loading, unauthorized, error } = useWorkPackage(numericId);
  const schema = workPackage ? cachedWorkPackageSchema(workPackage) : undefined;
  const attribute = useMemo(() => (schema ? findAttribute(schema, reference) : undefined), [schema, reference]);
  const value = useAttributeValue(workPackage, attribute, display);

  return useMemo(() => {
    if (unauthorized) return { state: 'unauthorized' };

    if (error || numericId === undefined) return { state: 'error' };

    if (loading || !workPackage) return { state: 'loading' };

    if (!schema) return { state: 'error' };

    if (!attribute) return { state: 'missing' };

    if (value.state !== 'ready') return { state: value.state };

    return { state: 'ready', workPackage, attribute, value: value.value };
  }, [unauthorized, error, numericId, loading, workPackage, schema, attribute, value]);
}

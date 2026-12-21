import type { HalElement, WorkPackage, WorkPackageSchema } from '../../../openProjectTypes';
import { formatDate, formatDateTime, type DateTimeSettings } from '../../../utils/dateTime';

export interface WorkPackageAttribute {
  key:string;
  // What the attribute macros resolve: the key, or the name of a custom field.
  reference:string;
  label:string;
  type:string;
  customField:boolean;
  // Long text renders as a block, which an inline element cannot hold.
  block:boolean;
}

interface FieldSchema {
  type?:unknown;
  name?:unknown;
}

const CUSTOM_FIELD_KEY = /^customField\d+$/;

// Bookkeeping fields, the derived twins of shown ones, and `version`, which
// `targetVersions` replaces and the macros already map onto it. `date` stays:
// it is the only date a milestone has.
const HIDDEN_KEYS = new Set([
  'id',
  'lockVersion',
  'readonly',
  'scheduleManually',
  'ignoreNonWorkingDays',
  'derivedStartDate',
  'derivedDueDate',
  'derivedEstimatedTime',
  'derivedRemainingTime',
  'derivedPercentageDone',
  'version',
]);

export function listAttributes(schema:WorkPackageSchema):WorkPackageAttribute[] {
  const attributes:WorkPackageAttribute[] = [];
  for (const [key, field] of Object.entries(schema)) {
    if (key.startsWith('_') || HIDDEN_KEYS.has(key)) continue;
    if (!field || typeof field !== 'object') continue;
    const { type, name } = field as FieldSchema;
    if (typeof type !== 'string' || typeof name !== 'string') continue;

    const customField = CUSTOM_FIELD_KEY.test(key);
    attributes.push({
      key,
      reference: customField ? name : key,
      label: name,
      type,
      customField,
      block: type === 'Formattable',
    });
  }

  return attributes;
}

export function sortByLabel(attributes:WorkPackageAttribute[], locale:string):WorkPackageAttribute[] {
  const collator = new Intl.Collator(locale, { sensitivity: 'base', numeric: true });
  const startsWithSymbol = (label:string) => !/^[\p{L}\p{N}]/u.test(label);
  return [...attributes].sort((first, second) => (
    Number(startsWithSymbol(first.label)) - Number(startsWithSymbol(second.label))
    || collator.compare(first.label, second.label)
  ));
}

// As in the attribute macros, so a reference survives the deprecation of
// `version` and a change of the type to a milestone.
const KEY_ALIASES:Record<string, string> = {
  version: 'targetVersions',
  startDate: 'date',
  dueDate: 'date',
};

// Resolves a reference the way the attribute macros do: by the localized name
// first, then by the key.
export function findAttribute(schema:WorkPackageSchema, reference:string):WorkPackageAttribute | undefined {
  const attributes = listAttributes(schema);
  return attributes.find((attribute) => attribute.label === reference)
    ?? attributes.find((attribute) => attribute.key === reference)
    ?? attributes.find((attribute) => attribute.key === KEY_ALIASES[reference]);
}

export const EMPTY_VALUE = '–';

export const usesDateTimeSettings = (attribute:WorkPackageAttribute):boolean =>
  attribute.type === 'Date' || attribute.type === 'DateTime';

export interface FormatOptions extends DateTimeSettings {
  yes:string;
  no:string;
  days:(count:number) => string;
}

interface LinkValue { title?:string | null; href?:string | null }
type TitledLink = LinkValue & { title:string };

const nonEmptyString = (value:unknown):string | undefined => (typeof value === 'string' && value !== '' ? value : undefined);

type Links = Record<string, LinkValue | LinkValue[] | null | undefined>;

const linksOfWorkPackage = (workPackage:WorkPackage) => workPackage._links as Links | null | undefined;

/** The links an attribute holds, or undefined when it is no link at all. */
function linksOf(workPackage:WorkPackage, attribute:WorkPackageAttribute):TitledLink[] | undefined {
  const links = linksOfWorkPackage(workPackage);
  if (!links || !(attribute.key in links)) return undefined;
  const link = links[attribute.key];
  return (Array.isArray(link) ? link : link ? [link] : []).filter((entry):entry is TitledLink => Boolean(entry.title));
}

const isLinkedCollection = (attribute:WorkPackageAttribute) => attribute.type === 'Collection';

const singleLink = (link:Links[string]) => (link && !Array.isArray(link) ? link : undefined);

// The collection endpoint embeds none of these, so they are loaded on their own.
export function linkedCollectionHref(workPackage:WorkPackage, attribute:WorkPackageAttribute):string | undefined {
  if (!isLinkedCollection(attribute)) return undefined;
  return nonEmptyString(singleLink(linksOfWorkPackage(workPackage)?.[attribute.key])?.href);
}

// Intl.NumberFormat rounds to 3 fraction digits by default, which would cut off
// units entered with more precision. 15 significant digits is the most a double
// keeps exactly, so the entered value is shown in full without floating-point
// noise like 0.30000000000000004.
const DOUBLE_SIGNIFICANT_DIGITS = 15;

function formatUnits(units:number, locale:string):string {
  return new Intl.NumberFormat(locale, { maximumSignificantDigits: DOUBLE_SIGNIFICANT_DIGITS }).format(units);
}

function formatElement(element:HalElement, locale:string):string | undefined {
  const { spentUnits, name, _links: links } = element;
  const costType = nonEmptyString(singleLink(links?.costType)?.title);
  if (typeof spentUnits === 'number' && costType) return `${formatUnits(spentUnits, locale)} ${costType}`;

  return nonEmptyString(singleLink(links?.self)?.title) ?? nonEmptyString(name);
}

function formatCollection(elements:readonly HalElement[], locale:string):string {
  const parts = elements.map((element) => formatElement(element, locale)).filter((part) => part !== undefined);
  return parts.length > 0 ? parts.join(', ') : EMPTY_VALUE;
}

const ISO_DURATION = /^P(?:(\d+(?:\.\d+)?)D)?(?:T(?:(\d+(?:\.\d+)?)H)?(?:(\d+(?:\.\d+)?)M)?(?:(\d+(?:\.\d+)?)S)?)?$/;

function durationInHours(value:string):number | undefined {
  const match = ISO_DURATION.exec(value);
  if (!match) return undefined;

  const [days, hours, minutes, seconds] = match.slice(1).map((part) => Number(part ?? 0));
  return days * 24 + hours + minutes / 60 + seconds / 3600;
}

function formatDuration(attribute:WorkPackageAttribute, value:string, options:FormatOptions):string {
  const hours = durationInHours(value);
  if (hours === undefined) return value;

  if (attribute.key === 'duration') return options.days(Math.round(hours / 24 * 100) / 100);

  const formattedHours = new Intl.NumberFormat(options.locale, { maximumFractionDigits: 2 }).format(hours);
  return `${formattedHours} h`;
}

function formatNumber(attribute:WorkPackageAttribute, value:number, locale:string):string {
  const formatted = new Intl.NumberFormat(locale).format(value);
  return attribute.key === 'percentageDone' ? `${formatted}%` : formatted;
}

function formatScalar(attribute:WorkPackageAttribute, value:unknown, options:FormatOptions):string {
  if (typeof value === 'boolean') return value ? options.yes : options.no;
  if (typeof value === 'number') return formatNumber(attribute, value, options.locale);
  if (typeof value !== 'string') return EMPTY_VALUE;

  if (attribute.type === 'Duration') return formatDuration(attribute, value, options);
  if (attribute.type === 'Date') return formatDate(value, options) || value;
  if (attribute.type === 'DateTime') return formatDateTime(value, options) || value;

  return value;
}

export function formatAttributeValue(
  workPackage:WorkPackage,
  attribute:WorkPackageAttribute,
  options:FormatOptions,
  linkedCollection:readonly HalElement[] = [],
):string {
  if (isLinkedCollection(attribute)) return formatCollection(linkedCollection, options.locale);

  const links = linksOf(workPackage, attribute);
  if (links) return links.length > 0 ? links.map((link) => link.title).join(', ') : EMPTY_VALUE;

  const value = (workPackage as unknown as Record<string, unknown>)[attribute.key];
  if (value === null || value === undefined || value === '') return EMPTY_VALUE;

  if (Array.isArray(value)) {
    const parts = value.map((entry) => formatScalar(attribute, entry, options)).filter((part) => part !== EMPTY_VALUE);
    return parts.length > 0 ? parts.join(', ') : EMPTY_VALUE;
  }

  return formatScalar(attribute, value, options);
}

export type AttributeValueKind = 'type' | 'status' | 'priority' | 'principal' | 'plain';

const PRINCIPAL_TYPES = new Set(['User', '[]User']);

export function valueKindOf(attribute:WorkPackageAttribute):AttributeValueKind {
  if (attribute.key === 'type' || attribute.key === 'status' || attribute.key === 'priority') return attribute.key;
  return PRINCIPAL_TYPES.has(attribute.type) ? 'principal' : 'plain';
}

export interface Principal {
  name:string;
  href?:string;
}

export function principalsOf(workPackage:WorkPackage, attribute:WorkPackageAttribute):Principal[] {
  return (linksOf(workPackage, attribute) ?? []).map((link) => ({ name: link.title, href: link.href ?? undefined }));
}

/** The long text of a block attribute, as OpenProject rendered it. */
export function formattedHtmlOf(workPackage:WorkPackage, attribute:WorkPackageAttribute):string {
  const value = (workPackage as unknown as Record<string, unknown>)[attribute.key];
  if (!value || typeof value !== 'object') return '';
  const { html } = value as { html?:unknown };
  return typeof html === 'string' ? html : '';
}

import { hashTargetForCount } from '../components/HashMenu/hashTrigger';
import type { BlockWpSize, InlineWpSize } from '../components/WorkPackage/types';
import { parseWorkPackageUrl, validWorkPackageId, WP_ID_TEXT_PATTERN } from '../services/openProjectApi/workPackages';

/** The forms a reference may take; a missing size means it cannot take that form. */
export interface ReferenceSizes {
  inline?:InlineWpSize;
  block?:BlockWpSize;
}

export interface WorkPackageReference {
  wp:string;
  sizes:ReferenceSizes;
  start:number;
  end:number;
  /** Set for references written as a URL. */
  href?:string;
}

export const URL_REFERENCE_SIZES:ReferenceSizes = { inline: 's', block: 'm' };

// The hash reference boundaries mirror OpenProject::TextFormatting::Matchers::ResourceLinksMatcher.
const REFERENCE = new RegExp(
  String.raw`(?<url>https?://\S+)`
  + String.raw`|(?<=^|[\s(,~\-\[>])(?<hashes>#+)(?<id>${WP_ID_TEXT_PATTERN})(?=$|[\s,~)\]<]|[^\w\s](?:\W|$))`,
  'g'
);

const URL_TRAILING_PUNCTUATION = /[.,;:!?)\]}'"]+$/;

/**
 * Finds the work package references in plain text: URLs of this OpenProject
 * instance and `#id` style references, whose number of hashes picks the size
 * just like in the hash menu.
 */
export function findWorkPackageReferences(text:string):WorkPackageReference[] {
  const references:WorkPackageReference[] = [];
  for (const match of text.matchAll(REFERENCE)) {
    const { url, hashes, id } = match.groups ?? {};
    const reference = url
      ? urlReference(url, match.index)
      : hashReference(hashes, id, match.index);
    if (reference) references.push(reference);
  }
  return references;
}

function urlReference(url:string, start:number):WorkPackageReference | null {
  const href = url.replace(URL_TRAILING_PUNCTUATION, '');
  const wp = parseWorkPackageUrl(href);
  if (wp === null) return null;

  return { wp, sizes: URL_REFERENCE_SIZES, start, end: start + href.length, href };
}

function hashReference(hashes:string, id:string, start:number):WorkPackageReference | null {
  const wp = validWorkPackageId(id);
  const target = hashTargetForCount(hashes.length);
  if (wp === null || target.kind === 'none') return null;

  const sizes = target.kind === 'inline' ? { inline: target.size } : { block: target.size };
  return { wp, sizes, start, end: start + hashes.length + id.length };
}

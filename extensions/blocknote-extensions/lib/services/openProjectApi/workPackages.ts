import type { HalCollection, HalElement, WorkPackage, WorkPackageSchema } from '../../openProjectTypes';
import { get, instancePathOf, instancePathOfLink, instanceUrl } from './client';
import { OpenProjectApiError } from './errors';
import { typeaheadFilter } from './filters';

export function linkToWorkPackage(displayId:string):string {
  return instanceUrl(`/wp/${encodeURIComponent(displayId)}`);
}

export function linkToNewWorkPackage(projectId?:string):string {
  return projectId
    ? instanceUrl(`/projects/${encodeURIComponent(projectId)}/work_packages/new`)
    : instanceUrl('/work_packages/new');
}

const WP_ID_URL_PATTERN = '\\d+|[A-Za-z][A-Za-z0-9_]*-\\d+';

// Case-sensitive, like the work package references of OpenProject's text formatting.
export const WP_ID_TEXT_PATTERN = '\\d+|[A-Z][A-Z0-9_]*-\\d+';

const WP_ID_REGEX = new RegExp(`^(?:${WP_ID_URL_PATTERN})$`);
const WP_URL_REGEX = new RegExp(`^/(?:wp|(?:projects/[^/]+/)?work_packages)(?:/details)?/(${WP_ID_URL_PATTERN})(?:[/?#]|$)`);

export function isWorkPackageIdentifier(value:string):boolean {
  return WP_ID_REGEX.test(value);
}

/**
 * Parses a URL of this OpenProject instance pointing to a work package.
 * Recognizes `/wp/{id}`, `/work_packages/{id}` and
 * `/projects/{identifier}/work_packages/{id}` paths, including
 * `/work_packages/details/{id}`, trailing tab segments (`/activity`, ...),
 * query strings and hashes. The id may be numeric (`123`) or a semantic
 * identifier (`PROJ-42`, mirroring WP_ID_URL_PATTERN in the frontend).
 * Returns the work package identifier as a string, or null for any other URL.
 */
export function parseWorkPackageUrl(url:string):string | null {
  const path = instancePathOf(url);
  if (path === null) return null;
  const match = WP_URL_REGEX.exec(path);
  return match ? validWorkPackageId(match[1]) : null;
}

export function validWorkPackageId(id:string):string | null {
  return /^\d+$/.test(id) && Number(id) === 0 ? null : id;
}

export function fetchWorkPackage(id:string | number):Promise<WorkPackage> {
  const identifier = String(id);
  if (!WP_ID_REGEX.test(identifier)) {
    return Promise.reject(new OpenProjectApiError(`Invalid work package ID: ${id}`));
  }
  return get<WorkPackage>(`/api/v3/work_packages/${encodeURIComponent(identifier)}`);
}

/*  Keeps the filter short enough for any proxy's URL limit.  */
const WORK_PACKAGES_PER_REQUEST = 100;

export interface WorkPackageBatch {
  workPackages:WorkPackage[];
  schemas:WorkPackageSchema[];
}

type WorkPackagePage = HalCollection<WorkPackage> & {
  _embedded?:{ schemas?:HalCollection<WorkPackageSchema> };
};

async function fetchWorkPackagesPaged(ids:number[]):Promise<WorkPackageBatch> {
  const batch:WorkPackageBatch = { workPackages: [], schemas: [] };
  let offset = 1;

  for (;;) {
    const params = new URLSearchParams({
      filters: JSON.stringify([{ id: { operator: '=', values: ids.map(String) } }]),
      // Without it, a single deleted or invisible work package fails the whole request.
      valid_subset: 'true',
      sortBy: JSON.stringify([['id', 'asc']]),
      pageSize: String(ids.length),
      offset: String(offset),
    });
    const page = await get<WorkPackagePage>(`/api/v3/work_packages?${params.toString()}`);
    const elements = page._embedded?.elements ?? [];
    const total = page.total ?? elements.length;

    // With none of the ids valid, the API drops the filter and answers with unrelated work packages.
    if (total > ids.length) return { workPackages: [], schemas: [] };

    batch.workPackages.push(...elements);
    batch.schemas.push(...page._embedded?.schemas?._embedded?.elements ?? []);
    // The instance may cap the page size below the one asked for.
    if (elements.length === 0 || batch.workPackages.length >= total) return batch;
    offset += 1;
  }
}

/**
 * Loads the given work packages and their schemas in as few requests as
 * possible. Work packages that do not exist or are not visible are missing
 * from the result.
 */
export async function fetchWorkPackages(ids:readonly number[]):Promise<WorkPackageBatch> {
  const wanted = [...new Set(ids)].filter((id) => Number.isSafeInteger(id) && id > 0);

  const chunks:number[][] = [];
  for (let start = 0; start < wanted.length; start += WORK_PACKAGES_PER_REQUEST) {
    chunks.push(wanted.slice(start, start + WORK_PACKAGES_PER_REQUEST));
  }

  const batches = await Promise.all(chunks.map(fetchWorkPackagesPaged));
  const requested = new Set(wanted);
  return {
    workPackages: batches.flatMap((batch) => batch.workPackages).filter((workPackage) => requested.has(workPackage.id)),
    schemas: batches.flatMap((batch) => batch.schemas),
  };
}

export async function fetchLinkedCollection(href:string):Promise<HalElement[]> {
  const endpoint = instancePathOfLink(href);
  if (endpoint === null) throw new OpenProjectApiError(`Unexpected linked collection href: ${href}`);

  const data = await get<HalCollection<HalElement>>(endpoint);
  return data._embedded?.elements ?? [];
}

interface SearchWorkPackagesOptions {
  limit?:number;
}

export async function searchWorkPackages(
  query:string,
  { limit }:SearchWorkPackagesOptions = {}
):Promise<WorkPackage[]> {
  const params = new URLSearchParams({
    filters: JSON.stringify([typeaheadFilter(query)]),
    sortBy: JSON.stringify([['exactMatch', 'desc'], ['updatedAt', 'desc']]),
  });
  if (limit !== undefined) {
    params.set('pageSize', String(limit));
  }

  const data = await get<HalCollection<WorkPackage>>(`/api/v3/work_packages?${params.toString()}`);
  return data._embedded?.elements ?? [];
}

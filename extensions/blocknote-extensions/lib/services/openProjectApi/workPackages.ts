import type { HalCollection, HalElement, WorkPackage, WorkPackageSchema } from '../../openProjectTypes';
import { get, instancePathOf, instancePathOfLink, instanceUrl } from './client';
import { OpenProjectApiError } from './errors';
import { fetchByIds } from './fetchByIds';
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
  if (!match) return null;
  const id = match[1];
  if (/^\d+$/.test(id)) return Number(id) > 0 ? id : null;
  return id;
}

export function fetchWorkPackage(id:string | number):Promise<WorkPackage> {
  const identifier = String(id);
  if (!WP_ID_REGEX.test(identifier)) {
    return Promise.reject(new OpenProjectApiError(`Invalid work package ID: ${id}`));
  }
  return get<WorkPackage>(`/api/v3/work_packages/${encodeURIComponent(identifier)}`);
}

export interface WorkPackageBatch {
  workPackages:WorkPackage[];
  schemas:WorkPackageSchema[];
}

type WorkPackagePage = HalCollection<WorkPackage> & {
  _embedded?:{ schemas?:HalCollection<WorkPackageSchema> };
};

export async function fetchWorkPackages(ids:readonly number[]):Promise<WorkPackageBatch> {
  const { elements, pages } = await fetchByIds<WorkPackage, WorkPackagePage>('/api/v3/work_packages', ids, {
    // Without it, a single deleted or invisible work package fails the whole request.
    valid_subset: 'true',
  });

  return {
    workPackages: elements,
    schemas: pages.flatMap((page) => page._embedded?.schemas?._embedded?.elements ?? []),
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

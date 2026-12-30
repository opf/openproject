import type { HalElement, HalLink, WorkPackage, WorkPackageSchema } from '../openProjectTypes';
import { OpenProjectApiError } from './openProjectApi/errors';
import { createBatchLoader } from '../utils/batchLoader';
import { track } from '../utils/inFlight';
import { fetchLinkedCollection, fetchWorkPackages, type WorkPackageBatch } from './openProjectApi/workPackages';

interface LoadedBatch {
  workPackages:Map<number, WorkPackage>;
  schemas:Map<string, WorkPackageSchema>;
}

interface LoadedWorkPackage {
  workPackage:WorkPackage;
  schemas:Map<string, WorkPackageSchema>;
}

const cache = new Map<number, WorkPackage>();
const schemaCache = new Map<string, WorkPackageSchema>();
const inFlight = new Map<number, Promise<LoadedWorkPackage>>();
const collectionCache = new Map<string, HalElement[]>();
const collectionsInFlight = new Map<string, Promise<HalElement[]>>();

export function cachedWorkPackage(id:number):WorkPackage | undefined {
  return cache.get(id);
}

export function cachedWorkPackageSchema(workPackage:WorkPackage):WorkPackageSchema | undefined {
  const href = workPackage._links?.schema?.href;
  return href ? schemaCache.get(href) : undefined;
}

export function clearWorkPackageCache():void {
  cache.clear();
  schemaCache.clear();
  inFlight.clear();
  collectionCache.clear();
  collectionsInFlight.clear();
}

function selfHref(schema:WorkPackageSchema):string | null | undefined {
  return (schema._links as { self?:HalLink } | undefined)?.self?.href;
}

function indexBatch({ workPackages, schemas }:WorkPackageBatch):LoadedBatch {
  return {
    workPackages: new Map(workPackages.map((workPackage) => [workPackage.id, workPackage])),
    schemas: new Map(schemas.flatMap((schema) => {
      const href = selfHref(schema);
      return href ? [[href, schema] as const] : [];
    })),
  };
}

const loadInBatch = createBatchLoader(async (ids) => indexBatch(await fetchWorkPackages(ids)));

function workPackageIn(batch:LoadedBatch, id:number):WorkPackage {
  const workPackage = batch.workPackages.get(id);
  // The single resource answers 404 for both, and so do we.
  if (!workPackage) throw new OpenProjectApiError(`Work package ${id} not found or not visible`, 404);

  return workPackage;
}

export function loadWorkPackage(id:number):Promise<WorkPackage> {
  const cached = cache.get(id);
  if (cached) return Promise.resolve(cached);

  const loaded = inFlight.get(id) ?? track(
    inFlight,
    id,
    loadInBatch(id).then((batch) => ({ workPackage: workPackageIn(batch, id), schemas: batch.schemas })),
    ({ workPackage, schemas }) => {
      cache.set(id, workPackage);
      schemas.forEach((schema, href) => schemaCache.set(href, schema));
    },
  );

  return loaded.then(({ workPackage }) => workPackage);
}

export function cachedLinkedCollection(href:string):HalElement[] | undefined {
  return collectionCache.get(href);
}

export function loadLinkedCollection(href:string):Promise<HalElement[]> {
  const cached = collectionCache.get(href);
  if (cached) return Promise.resolve(cached);

  return collectionsInFlight.get(href)
    ?? track(collectionsInFlight, href, fetchLinkedCollection(href), (elements) => collectionCache.set(href, elements));
}

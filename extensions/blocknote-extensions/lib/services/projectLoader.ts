import type { Project } from '../openProjectTypes';
import { createBatchLoader } from '../utils/batchLoader';
import { track } from '../utils/inFlight';
import { OpenProjectApiError } from './openProjectApi/errors';
import { fetchProject, fetchProjects, fetchProjectSchema } from './openProjectApi/projects';

type ProjectSchema = Record<string, unknown>;

export interface LoadedProject {
  project:Project;
  schema:ProjectSchema;
}

const cache = new Map<string, LoadedProject>();
const inFlight = new Map<string, Promise<LoadedProject>>();
let schemaLoad:Promise<ProjectSchema> | undefined;

export function clearProjectCache():void {
  cache.clear();
  inFlight.clear();
  schemaLoad = undefined;
}

function loadSchema():Promise<ProjectSchema> {
  schemaLoad ??= fetchProjectSchema().catch((error:unknown) => {
    schemaLoad = undefined;
    throw error;
  });

  return schemaLoad;
}

// All projects share one schema, which names the custom fields of every project.
// A project itself only carries those enabled for it.
function enabledSchemaOf(project:Project, schema:ProjectSchema):ProjectSchema {
  return Object.fromEntries(
    Object.entries(schema).filter(([key]) => key in project || key in project._links)
  );
}

const loadInBatch = createBatchLoader(async (ids) => (
  new Map((await fetchProjects(ids)).map((project) => [project.id, project]))
));

async function projectOf(reference:string):Promise<Project> {
  const project = /^\d+$/.test(reference)
    ? (await loadInBatch(Number(reference))).get(Number(reference))
    : await fetchProject(reference);

  // A macro may say `schema`, which the API answers with the schema instead of a project.
  if (typeof project?.id !== 'number') {
    throw new OpenProjectApiError(`Project ${reference} not found or not visible`, 404);
  }
  return project;
}

export function cachedProject(id:string):LoadedProject | undefined {
  return cache.get(id);
}

export function loadProject(id:string):Promise<LoadedProject> {
  const cached = cache.get(id);
  if (cached) return Promise.resolve(cached);

  return inFlight.get(id) ?? track(
    inFlight,
    id,
    Promise.all([projectOf(id), loadSchema()])
      .then(([project, schema]) => ({ project, schema: enabledSchemaOf(project, schema) })),
    (loaded) => {
      cache.set(id, loaded);
      // A macro may name the project by its identifier, while its nodes ask by id.
      cache.set(String(loaded.project.id), loaded);
    },
  );
}

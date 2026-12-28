import type { Project } from '../openProjectTypes';
import { track } from '../utils/inFlight';
import { OpenProjectApiError } from './openProjectApi/errors';
import { fetchProject, fetchProjectSchema } from './openProjectApi/projects';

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

export function cachedProject(id:string):LoadedProject | undefined {
  return cache.get(id);
}

export function loadProject(id:string):Promise<LoadedProject> {
  const cached = cache.get(id);
  if (cached) return Promise.resolve(cached);

  return inFlight.get(id) ?? track(
    inFlight,
    id,
    Promise.all([fetchProject(id), loadSchema()])
      .then(([project, schema]) => {
        // A macro may say `schema`, which the API answers with the schema instead of a project.
        if (typeof project.id !== 'number') throw new OpenProjectApiError('Not a project', 404);
        return { project, schema: enabledSchemaOf(project, schema) };
      }),
    (loaded) => {
      cache.set(id, loaded);
      // A macro may name the project by its identifier, while its nodes ask by id.
      cache.set(String(loaded.project.id), loaded);
    },
  );
}

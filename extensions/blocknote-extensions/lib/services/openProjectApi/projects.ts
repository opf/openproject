import type { Project } from '../../openProjectTypes';
import { get, instanceUrl } from './client';
import { fetchByIds } from './fetchByIds';

// Workspaces are projects, programs and portfolios alike.
export const WORKSPACES_ENDPOINT = '/api/v3/workspaces';

export function linkToProject(identifier:string):string {
  return instanceUrl(`/projects/${encodeURIComponent(identifier)}`);
}

export function fetchProject(id:string):Promise<Project> {
  return get<Project>(`${WORKSPACES_ENDPOINT}/${encodeURIComponent(id)}`);
}

export async function fetchProjects(ids:readonly number[]):Promise<Project[]> {
  return (await fetchByIds<Project>(WORKSPACES_ENDPOINT, ids)).elements;
}

export function fetchProjectSchema():Promise<Record<string, unknown>> {
  return get<Record<string, unknown>>(`${WORKSPACES_ENDPOINT}/schema`);
}

import type { Project } from '../../openProjectTypes';
import { get, instanceUrl } from './client';

// Workspaces are projects, programs and portfolios alike.
export const WORKSPACES_ENDPOINT = '/api/v3/workspaces';

export function linkToProject(identifier:string):string {
  return instanceUrl(`/projects/${encodeURIComponent(identifier)}`);
}

export function fetchProject(id:string):Promise<Project> {
  return get<Project>(`${WORKSPACES_ENDPOINT}/${encodeURIComponent(id)}`);
}

export function fetchProjectSchema():Promise<Record<string, unknown>> {
  return get<Record<string, unknown>>(`${WORKSPACES_ENDPOINT}/schema`);
}

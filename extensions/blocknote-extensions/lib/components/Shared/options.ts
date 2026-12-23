import type { HalResource } from '../../openProjectTypes';

export interface AllowedValue {
  href:string;
  label:string;
  identifier?:string;
  favored?:boolean;
  ancestors?:string[];
}

export interface ListedValue extends AllowedValue {
  depth:number;
  hasChildren:boolean;
  expanded:boolean;
  position:number;
  levelSize:number;
}

function labelOfResource(resource:HalResource):string {
  return resource.name ?? resource.subject ?? resource.value ?? resource._links?.self?.title ?? '';
}

function ancestorsOf(resource:HalResource):string[] {
  const links = resource._links;
  const named = links?.ancestors ?? (links?.parent ? [links.parent] : []);
  return named.flatMap((link) => (typeof link.href === 'string' ? [link.href] : []));
}

export function toAllowedValues(resources:HalResource[]):AllowedValue[] {
  return resources.flatMap((resource) => {
    const href = resource._links?.self?.href;
    if (!href) return [];

    const label = labelOfResource(resource);
    if (!label) return [];

    const ancestors = ancestorsOf(resource);

    return [{
      href,
      label,
      ...(resource.identifier ? { identifier: resource.identifier } : {}),
      ...(resource.favorited ? { favored: true } : {}),
      ...(ancestors.length > 0 ? { ancestors } : {}),
    }];
  });
}

export function isNested(values:AllowedValue[]):boolean {
  return values.some((value) => (value.ancestors?.length ?? 0) > 0);
}

export function listedValues(values:AllowedValue[], expanded:ReadonlySet<string>):ListedValue[] {
  const present = new Set(values.map((value) => value.href));
  const childrenOf = new Map<string, AllowedValue[]>();
  const roots:AllowedValue[] = [];

  for (const value of values) {
    const parent = (value.ancestors ?? [])
      .filter((ancestor) => ancestor !== value.href && present.has(ancestor))
      .pop();

    if (parent === undefined) {
      roots.push(value);
      continue;
    }

    const siblings = childrenOf.get(parent);
    if (siblings) siblings.push(value);
    else childrenOf.set(parent, [value]);
  }

  const listed:ListedValue[] = [];
  const walk = (siblings:AllowedValue[], depth:number) => {
    siblings.forEach((value, index) => {
      const children = childrenOf.get(value.href) ?? [];
      const isExpanded = children.length > 0 && expanded.has(value.href);

      listed.push({
        ...value,
        depth,
        hasChildren: children.length > 0,
        expanded: isExpanded,
        position: index + 1,
        levelSize: siblings.length,
      });
      if (isExpanded) walk(children, depth + 1);
    });
  };
  walk(roots, 0);

  return listed;
}

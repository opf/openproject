import { http, HttpResponse } from 'msw';
import { mockOtherProject, mockProject, mockProjectSchema } from './projectAttributes';
import {
  mockAttributeSchema,
  mockAttributeWorkPackage,
  mockMilestoneSchema,
  mockMilestoneWorkPackage,
  mockSpentUnits,
  SPENT_UNITS_HREF,
} from './workPackageAttributes';

// A single red pixel.
const MIRA_AVATAR = Uint8Array.from(
  atob('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP4z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg=='),
  (character) => character.charCodeAt(0),
);

export const mockWorkPackage = {
  id: 123,
  displayId: '123',
  subject: 'Fix login bug',
  _links: {
    self:   { href: '/api/v3/work_packages/123' },
    type:   { title: 'Bug',         href: '/api/v3/types/1'    },
    status: { title: 'In Progress', href: '/api/v3/statuses/1' },
    assignee: null,
  },
};

export const mockWorkPackage2 = {
  id: 456,
  displayId: '456',
  subject: 'Add dark mode',
  _links: {
    self:   { href: '/api/v3/work_packages/456' },
    type:   { title: 'Feature', href: '/api/v3/types/2' },
    status: { title: 'Open',    href: '/api/v3/statuses/2' },
    assignee: null,
  },
};

export const mockWorkPackageWithSemanticId = {
  id: 789,
  displayId: 'DWPS-1',
  subject: 'Semantic ID work package',
  _links: {
    self:   { href: '/api/v3/work_packages/789' },
    type:   { title: 'Feature', href: '/api/v3/types/2' },
    status: { title: 'Open',    href: '/api/v3/statuses/2' },
    assignee: null,
  },
};

export const mockCreatedWorkPackage = {
  id: 999,
  displayId: '999',
  subject: 'Freshly created work package',
  _links: {
    self:   { href: '/api/v3/work_packages/999' },
    type:   { title: 'Task', href: '/api/v3/types/1'    },
    status: { title: 'New',  href: '/api/v3/statuses/1' },
    assignee: null,
  },
};

export const SUBJECT_MAX_LENGTH = 255;

const subjectSchema = {
  type: 'String', name: 'Subject', required: true, hasDefault: false, writable: true,
  maxLength: SUBJECT_MAX_LENGTH,
};

export const TYPE_WITH_GENERATED_SUBJECT = '/api/v3/types/4';
export const GENERATED_SUBJECT_HINT = 'Automatically generated through type Phase';
const GENERATED_SUBJECT = 'Phase 999';

const generatedSubjectSchema = {
  ...subjectSchema, hasDefault: true, writable: false, placeholder: GENERATED_SUBJECT_HINT,
};

const projectSchema = {
  type: 'Project', name: 'Project', required: true, hasDefault: false, writable: true, location: '_links',
  _links: { allowedValues: { href: '/api/v3/work_packages/available_projects' } },
};

const typeSchema = {
  type: 'Type', name: 'Type', required: true, hasDefault: false, writable: true, location: '_links',
  _links: {
    allowedValues: [
      { href: '/api/v3/types/1', title: 'Task' },
      { href: '/api/v3/types/2', title: 'Bug' },
      { href: '/api/v3/types/3', title: 'Milestone' },
      { href: TYPE_WITH_GENERATED_SUBJECT, title: 'Phase' },
    ],
  },
};

const assigneeSchema = {
  type: 'User', name: 'Assignee', required: false, hasDefault: false, writable: true, location: '_links',
  _links: { allowedValues: { href: '/api/v3/projects/1/available_assignees' } },
};

const prioritySchema = {
  type: 'Priority', name: 'Priority', required: true, hasDefault: true, writable: true, location: '_links',
  _links: { allowedValues: [{ href: '/api/v3/priorities/8', title: 'Normal' }] },
};

const statusSchema = {
  type: 'Status', name: 'Status', required: true, hasDefault: true, writable: true, location: '_links',
  _links: {
    allowedValues: [
      { href: '/api/v3/statuses/1', title: 'New' },
      { href: '/api/v3/statuses/2', title: 'In progress' },
    ],
  },
};

const supervisorSchema = {
  type: 'User', name: 'Supervisor', required: true, hasDefault: false, writable: true, location: '_links',
  _links: {
    allowedValues: {
      href: '/api/v3/principals?filters=%5B%7B%22status%22%3A%7B%22operator%22%3A%22!%22%2C%22values%22%3A%5B%223%22%5D%7D%7D%5D&pageSize=-1',
    },
  },
};

const needsDocumentationSchema = {
  type: 'Boolean', name: 'Needs documentation', required: true, hasDefault: false, writable: true,
};

const departmentSchema = {
  type: 'CustomOption', name: 'Department', required: true, hasDefault: false, writable: true, location: '_links',
  _links: {
    allowedValues: [
      { href: '/api/v3/custom_options/7', title: 'Design' },
      { href: '/api/v3/custom_options/8', title: 'Development' },
    ],
  },
};

const TYPE_WITHOUT_DEPARTMENT = '/api/v3/types/3';

const labelsSchema = {
  type: '[]CustomOption', name: 'Labels', required: true, hasDefault: false, writable: true, location: '_links',
  _links: {
    allowedValues: [
      { href: '/api/v3/custom_options/11', title: 'Accessibility' },
      { href: '/api/v3/custom_options/12', title: 'Performance' },
      { href: '/api/v3/custom_options/13', title: 'Security' },
    ],
  },
};

export const reviewersSchema = {
  type: '[]User', name: 'Reviewers', required: true, hasDefault: false, writable: true, location: '_links',
  _links: { allowedValues: { href: '/api/v3/principals' } },
};

export interface FormRequestBody {
  _links?:Record<string, { href?:string }>;
}

export function createFormFor(body:FormRequestBody) {
  const projectHref = body._links?.project?.href;
  const typeHref = body._links?.type?.href;

  const schema:Record<string, unknown> = { _type: 'Schema', subject: subjectSchema, project: projectSchema };
  const links:Record<string, { href:string }> = {};
  const generatesSubject = typeHref === TYPE_WITH_GENERATED_SUBJECT;

  if (projectHref) {
    Object.assign(schema, { type: typeSchema, assignee: assigneeSchema, priority: prioritySchema });
    links.project = { href: projectHref };
    links.priority = { href: '/api/v3/priorities/8' };
    links.type = { href: '/api/v3/types/1' };
  }

  if (projectHref && typeHref) {
    Object.assign(schema, {
      status: statusSchema,
      customField1: supervisorSchema,
      customField2: needsDocumentationSchema,
      // The types of a project do not all bring the same attributes.
      ...(typeHref === TYPE_WITHOUT_DEPARTMENT ? {} : { customField3: departmentSchema }),
      customField4: labelsSchema,
    });
    if (generatesSubject) schema.subject = generatedSubjectSchema;
    links.type = { href: typeHref };
    links.status = { href: '/api/v3/statuses/1' };
  }

  return {
    _type: 'Form',
    _embedded: {
      // What may not be written is left out of the payload the API hands over.
      payload: { ...(generatesSubject ? {} : { subject: null }), scheduleManually: false, _links: links },
      schema,
      validationErrors: {},
    },
  };
}

function filterValues(request:Request, name:string):string[] | undefined {
  const raw = new URL(request.url).searchParams.get('filters');
  if (!raw) return undefined;

  try {
    const filters = JSON.parse(raw) as Record<string, { values?:string[] } | undefined>[];
    return filters.find((filter) => filter[name])?.[name]?.values;
  } catch { return undefined; }
}

function narrowed<T extends { id:number; name:string }>(elements:T[], request:Request) {
  const ids = filterValues(request, 'id');
  const term = (filterValues(request, 'typeahead')?.[0] ?? '').trim().toLowerCase();

  const matching = elements
    .filter((element) => !ids || ids.includes(String(element.id)))
    .filter((element) => !term || element.name.toLowerCase().includes(term));

  return HttpResponse.json({ _embedded: { elements: matching } });
}

function hasFavoredFilter(request:Request):boolean {
  const raw = new URL(request.url).searchParams.get('filters');
  if (!raw) return false;

  try {
    return (JSON.parse(raw) as Record<string, unknown>[]).some((filter) => 'favored' in filter);
  } catch { return false; }
}

function sortsByHierarchy(request:Request):boolean {
  return (new URL(request.url).searchParams.get('sortBy') ?? '').includes('lft');
}

/*  Any other id answers as a copy of the first work package, as with the single resource.  */
export function workPackageFor(id:string) {
  if (id === '321' || id === 'PROJ-321') return mockAttributeWorkPackage;
  if (id === '654' || id === 'PROJ-654') return mockMilestoneWorkPackage;
  if (id === '999') return mockCreatedWorkPackage;
  if (id === '789' || id === 'DWPS-1') return mockWorkPackageWithSemanticId;
  if (id === '456') return mockWorkPackage2;
  return { ...mockWorkPackage, id: Number(id), displayId: id };
}

/*  The ids of a batch load, which asks the collection for the given work packages.  */
export function requestedWorkPackageIds(request:Request):string[] | undefined {
  return filterValues(request, 'id');
}

const mockSchemas = [mockAttributeSchema, mockMilestoneSchema];

interface MockWorkPackage {
  id:number;
  _links?:{ schema?:{ href:string } } | null;
}

export function workPackageCollection(elements:MockWorkPackage[]) {
  const schemaHrefs = new Set(elements.map((element) => element._links?.schema?.href));
  const schemas = mockSchemas.filter((schema) => schemaHrefs.has(schema._links.self.href));

  return HttpResponse.json({
    total: elements.length,
    count: elements.length,
    _embedded: { elements, schemas: { _type: 'Collection', _embedded: { elements: schemas } } },
  });
}

const demoParent = { href: '/api/v3/projects/1', title: 'Demo project' };

/*  Deliberately in neither tree nor alphabetical order: the picker has to ask
    the API for the order of the nested set, as OpenProject itself does.  */
const availableProjects = [
  { id: 2, lft: 6, name: 'Scrum project', favorited: true, _links: { self: { href: '/api/v3/projects/2' } } },
  {
    id: 4,
    lft: 3,
    name: 'Demo sub 2',
    _links: { self: { href: '/api/v3/projects/4' }, ancestors: [demoParent] },
  },
  {
    id: 3,
    lft: 2,
    name: 'Demo sub 1',
    _links: { self: { href: '/api/v3/projects/3' }, ancestors: [demoParent] },
  },
  { id: 1, lft: 1, name: 'Demo project', _links: { self: { href: '/api/v3/projects/1' } } },
];

export const USER_TIME_ZONE = 'Pacific/Kiritimati';

export const configuration = {
  dateFormat: 'DD.MM.YYYY',
  timeFormat: 'HH:mm',
  startOfWeek: 1,
  _embedded: { userPreferences: { timeZone: USER_TIME_ZONE } },
};

const weekdays = [1, 2, 3, 4, 5, 6, 7].map((day) => ({ day, working: day < 6 }));

const mockProjects = [mockProject, mockOtherProject];

export const handlers = [
  http.get('http://localhost:3000/api/v3/configuration', () => HttpResponse.json(configuration)),

  http.get('http://localhost:3000/api/v3/days/week', () =>
    HttpResponse.json({ _embedded: { elements: weekdays } })
  ),

  http.get('http://localhost:3000/api/v3/days/non_working', () =>
    HttpResponse.json({ _embedded: { elements: [{ date: '2026-10-26', name: 'National holiday' }] } })
  ),

  http.get('http://localhost:3000/api/v3/work_packages/available_projects', ({ request }) => {
    const onlyFavored = hasFavoredFilter(request);
    const listed = availableProjects.filter((project) => !onlyFavored || project.favorited);

    return narrowed(
      sortsByHierarchy(request) ? [...listed].sort((one, other) => one.lft - other.lft) : listed,
      request
    );
  }),

  http.get('http://localhost:3000/api/v3/workspaces', ({ request }) => narrowed(mockProjects, request)),

  http.get('http://localhost:3000/api/v3/workspaces/schema', () => HttpResponse.json(mockProjectSchema)),

  http.get('http://localhost:3000/api/v3/workspaces/:id', ({ params }) => {
    const project = mockProjects.find(({ id, identifier }) => [String(id), identifier].includes(params.id as string));
    return project ? HttpResponse.json(project) : HttpResponse.json({ _type: 'Error' }, { status: 404 });
  }),

  http.get('http://localhost:3000/api/v3/projects/:id/available_assignees', ({ request }) =>
    narrowed([
      { id: 5, name: 'Elif Yildiz', _links: { self: { href: '/api/v3/users/5' } } },
      { id: 6, name: 'Bianca Fuchs', _links: { self: { href: '/api/v3/users/6' } } },
    ], request)
  ),

  http.get('http://localhost:3000/api/v3/principals', ({ request }) =>
    narrowed([
      { id: 7, name: 'Anna Kovalenko', _links: { self: { href: '/api/v3/users/7' } } },
      { id: 8, name: 'Peter Lang', _links: { self: { href: '/api/v3/users/8' } } },
    ], request)
  ),

  http.post('http://localhost:3000/api/v3/work_packages/form', async ({ request }) =>
    HttpResponse.json(createFormFor(await request.json() as FormRequestBody))
  ),

  http.post('http://localhost:3000/api/v3/work_packages', async ({ request }) => {
    const body = await request.json() as { subject?:string; _links?:{ type?:{ href?:string } } };
    const generates = body._links?.type?.href === TYPE_WITH_GENERATED_SUBJECT;
    if (!body.subject && !generates) {
      return HttpResponse.json({ _type: 'Error', message: 'Subject can\'t be blank.' }, { status: 422 });
    }
    return HttpResponse.json(
      { ...mockCreatedWorkPackage, subject: body.subject ?? GENERATED_SUBJECT },
      { status: 201 }
    );
  }),

  http.get('http://localhost:3000/api/v3/types', () =>
    HttpResponse.json({
      _embedded: {
        elements: [
          { id: '1', color: '#D35400' },
          { id: '2', color: '#27AE60' },
        ],
      },
    })
  ),

  http.get('http://localhost:3000/api/v3/statuses', () =>
    HttpResponse.json({
      _embedded: {
        elements: [
          { id: '1', color: '#2980B9' },
          { id: '2', color: '#95A5A6' },
        ],
      },
    })
  ),

  http.get('http://localhost:3000/api/v3/priorities', () =>
    HttpResponse.json({
      _embedded: {
        elements: [
          { id: '8', color: '#F1C40F' },
          { id: '9', color: '#E74C3C' },
        ],
      },
    })
  ),

  // Only Mira Hofmann has a picture; everyone else answers as OpenProject does without one.
  http.get('http://localhost:3000/api/v3/users/:id/avatar', ({ params }) =>
    params.id === '3'
      ? new HttpResponse(MIRA_AVATAR, { headers: { 'Content-Type': 'image/png' } })
      : new HttpResponse(null, { status: 404 })
  ),

  http.get(`http://localhost:3000${SPENT_UNITS_HREF}`, () => HttpResponse.json(mockSpentUnits)),

  http.get('http://localhost:3000/api/v3/work_packages/:id', ({ params }) =>
    HttpResponse.json(workPackageFor(String(params.id)))
  ),

  http.get('http://localhost:3000/api/v3/work_packages', ({ request }) => {
    const ids = requestedWorkPackageIds(request);
    if (ids) return workPackageCollection(ids.map(workPackageFor));

    return HttpResponse.json({
      _embedded: { elements: [mockWorkPackage, mockWorkPackage2, mockWorkPackageWithSemanticId] },
    });
  }),
];

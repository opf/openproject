const field = (type:string, name:string, location?:string) => ({
  type, name, required: false, hasDefault: false, writable: true, ...(location ? { location } : {}),
});

export const mockProjectSchema = {
  _type: 'Schema',
  _dependencies: [],
  _attributeGroups: [],
  id: field('Integer', 'ID'),
  name: field('String', 'Name'),
  identifier: field('String', 'Identifier'),
  description: field('Formattable', 'Description'),
  public: field('Boolean', 'Public'),
  active: field('Boolean', 'Active'),
  status: field('ProjectStatus', 'Status', '_links'),
  customField1: field('User', 'Budget owner', '_links'),
  customField2: field('Float', 'Budget'),
  customField3: field('String', 'Region'),
  _links: { self: { href: '/api/v3/workspaces/schema' } },
};

export const mockProject = {
  _type: 'Project',
  id: 11,
  identifier: 'apollo',
  name: 'Apollo program',
  description: { format: 'markdown', raw: 'To the moon', html: '<p>To the moon</p>' },
  public: false,
  active: true,
  customField2: 12.5,
  _links: {
    self: { href: '/api/v3/projects/11' },
    status: { href: '/api/v3/project_statuses/on_track', title: 'On track' },
    customField1: { href: '/api/v3/users/3', title: 'Mira Hofmann' },
  },
};

export const mockOtherProject = {
  _type: 'Program',
  id: 12,
  identifier: 'gemini',
  name: 'Gemini',
  public: true,
  active: true,
  customField3: 'Florida',
  _links: {
    self: { href: '/api/v3/programs/12' },
    status: { href: null },
  },
};

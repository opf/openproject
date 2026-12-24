export const en = {
  translation: {
    'slashMenu': {
      'title': 'Link existing work package',
      'subtext': 'Add a dynamic link to a single work package',
      'create': {
        'title': 'Create new work package',
        'subtext': 'Create a work package and link it here'
      },
      'aliases': {
        'workpackage': 'workpackage',
        'work package': 'work package',
        'wp': 'wp',
        'link': 'link',
        'create': 'create',
        'attribute': 'attribute',
        'project': 'project'
      },
      'attribute': {
        'title': 'Work package attribute',
        'subtext': 'Insert a live attribute or custom field'
      },
      'projectAttribute': {
        'title': 'Project attribute',
        'subtext': 'Insert a live attribute or custom field of a project'
      }
    },
    'formattingToolbar': {
      'createWorkPackage': 'Create work package'
    },
    'createWorkPackage': {
      'title': 'Create new work package',
      'close': 'Close',
      'cancel': 'Cancel',
      'create': 'Create',
      'creating': 'Creating…',
      'selectPlaceholder': 'Please select…',
      'searchPlaceholder': 'Type to search…',
      'loading': 'Loading…',
      'noResults': 'No results',
      'filterBy': 'Filter the list',
      'allValues': 'All',
      'favorites': 'Favorites',
      'clear': 'Clear',
      'deselect': 'Remove selection',
      'removeValue': 'Remove {{value}}',
      'openOptions': 'Show options',
      'closeOptions': 'Hide options',
      'subjectPlaceholder': 'Enter subject here',
      'subjectClipped': 'The selected text was too long and has been shortened to the first {{limit}} characters.',
      'projectPlaceholder': 'Select a project…',
      'loadFailed': 'The work package form could not be loaded: {{message}}',
      'notAllowed': 'You are not allowed to create work packages.',
      'validationFailed': 'Please correct the highlighted fields below.',
      'requiredField': 'This field is required.',
      'notANumber': 'Please enter a number.',
      'notAWholeNumber': 'Please enter a whole number, without a decimal separator.',
      'unsupportedField': '"{{field}}" cannot be set here.',
      'unsupportedRequired': 'This work package requires a field that cannot be set here.',
      'createInOpenProject': 'Create it in OpenProject'
    },
    'search': {
      'label': 'Link existing work package',
      'placeholder': 'Search by work package ID or subject',
      'dropdownAriaLabel': 'Work package search results',
      'noResults': 'No results',
      'error': 'Error. Unable to load content.',
      'createWorkPackage': 'Create new work package',
    },
    'unavailableWorkPackage': {
      'loading': {
        'header': 'Loading',
        'message': 'Please wait'
      },
      'unauthorized': {
        'header': 'Linked work package unavailable',
        'message': 'You do not have permission to see this',
        'short_message': 'Work package unavailable: no permission'
      },
      'error': {
        'header': 'Error',
        'message': 'Could not load work package',
        'short_message': 'Unavailable: error'
      }
    },
    'options': {
      'openInNewTab': 'Open in new tab',
      'openWorkPackage': 'Open {{id}}',
      'changeSize': 'Change size',
      'changeSizeAriaLabel': 'Change size: {{size}}',
      'menuAriaLabel': 'Options for work package {{id}}',
      'selectedAnnouncement': '{{description}}. Press Enter to open its options.',
      'remove': 'Remove',
      'removeAriaLabel': 'Remove work package',
      'openAriaLabel': 'Open work package {{id}} in new tab',
      'inlineSizeLabel': 'Inline size',
      'blockSizeLabel': 'Block size',
      'chipAriaLabel': 'Work package {{id}}',
      'idDash': 'dash',
    },
    'preview': {
      'showAriaLabel': 'Show details of work package {{id}}'
    },
    'sizes': {
      'xxs': { 'label': 'Tiny', 'desc': 'Identifier' },
      'xs': { 'label': 'Compact', 'desc': 'Type, Identifier, Subject' },
      's': { 'label': 'Regular', 'desc': 'Status, Type, Identifier, Subject' },
      'm': { 'label': 'Compact card', 'desc': 'Status, Type, Identifier, Subject' },
      'l': { 'label': 'Regular card', 'desc': 'Identifier, Subject, Type, Status, Parent, Project' },
      'xl': { 'label': 'Full card', 'desc': 'Identifier, Subject, Type, Status, Parent, Project, Description' }
    },
    'hashMenu': {
      'typeToSearch': 'Type to search work packages…'
    },
    'spinner': {
      'ariaLabel': 'Loading'
    },
    'workPackageAttribute': {
      'missing': '{{attribute}} unavailable',
      'yes': 'Yes',
      'no': 'No',
      'days_one': '{{count}} day',
      'days_other': '{{count}} days',
      'display': {
        'label': 'Label',
        'value': 'Value',
        'both': 'Label + value'
      },
      'options': {
        'menuAriaLabel': 'Options for {{attribute}} of work package {{id}}',
        'changeDisplay': 'Change what is shown',
        'changeDisplayAriaLabel': 'Change what is shown: {{display}}',
        'removeAriaLabel': 'Remove work package attribute',
        'selectedDescription': '{{attribute}} of work package {{id}}',
        'selectedValueDescription': '{{attribute}} of work package {{id}}: {{value}}'
      },
      'dialog': {
        'title': 'Insert work package attribute',
        'workPackage': 'Work package',
        'attribute': 'Attribute',
        'attributePlaceholder': 'Select an attribute…',
        'attributeDisabled': 'Select a work package first',
        'attributeLoading': 'Loading attributes…',
        'attributeUnavailable': 'Attributes unavailable',
        'loadFailed': 'The attributes of {{id}} could not be loaded.',
        'retry': 'Try again',
        'prefilled': 'Prefilled with your last selection',
        'notAvailable': '"{{attribute}}" is not available on {{id}}. Choose another attribute.',
        'show': 'Show',
        'preview': 'Preview',
        'previewEmpty': 'Choose a work package and an attribute',
        'insert': 'Insert'
      }
    },
    'projectAttribute': {
      'unauthorized': 'Project unavailable: no permission',
      'options': {
        'menuAriaLabel': 'Options for {{attribute}} of project {{id}}',
        'openAriaLabel': 'Open project {{id}} in new tab',
        'removeAriaLabel': 'Remove project attribute',
        'selectedDescription': '{{attribute}} of project {{id}}',
        'selectedValueDescription': '{{attribute}} of project {{id}}: {{value}}'
      },
      'dialog': {
        'title': 'Insert project attribute',
        'project': 'Project',
        'attributeDisabled': 'Select a project first',
        'previewEmpty': 'Choose a project and an attribute'
      }
    },
  }
};

import { INLINE_PROJECT_ATTRIBUTE_TYPE } from '../../../utils/nodeTypes';
import { ATTRIBUTE_DISPLAYS, DEFAULT_ATTRIBUTE_DISPLAY } from '../Shared/display';

export const projectAttributeInlineConfig = {
  type: INLINE_PROJECT_ATTRIBUTE_TYPE,
  propSchema: {
    projectId: { default: '' },
    identifier: { default: '' },
    // The name the attribute macros resolve: an attribute key ("status")
    // or a custom field name ("Budget owner").
    attribute: { default: '' },
    display: { default: DEFAULT_ATTRIBUTE_DISPLAY, values: ATTRIBUTE_DISPLAYS },
  },
  content: 'none' as const,
};

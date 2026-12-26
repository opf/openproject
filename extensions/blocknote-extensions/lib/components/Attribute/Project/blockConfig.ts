import { BLOCK_PROJECT_ATTRIBUTE_TYPE } from '../../../utils/nodeTypes';
import { projectAttributeInlineConfig } from './inlineConfig';

export const projectAttributeBlockConfig = {
  type: BLOCK_PROJECT_ATTRIBUTE_TYPE,
  propSchema: projectAttributeInlineConfig.propSchema,
  content: 'none' as const,
};

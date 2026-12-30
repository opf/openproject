export const INLINE_WP_TYPE = 'openProjectWorkPackageInline';
export const BLOCK_WP_TYPE = 'openProjectWorkPackageBlock';

export const INLINE_WP_ATTRIBUTE_TYPE = 'openProjectWorkPackageAttributeInline';
export const BLOCK_WP_ATTRIBUTE_TYPE = 'openProjectWorkPackageAttributeBlock';

export const INLINE_PROJECT_ATTRIBUTE_TYPE = 'openProjectProjectAttributeInline';
export const BLOCK_PROJECT_ATTRIBUTE_TYPE = 'openProjectProjectAttributeBlock';

export const INLINE_NODE_TYPES:string[] = [INLINE_WP_TYPE, INLINE_WP_ATTRIBUTE_TYPE, INLINE_PROJECT_ATTRIBUTE_TYPE];
export const BLOCK_NODE_TYPES:string[] = [BLOCK_WP_TYPE, BLOCK_WP_ATTRIBUTE_TYPE, BLOCK_PROJECT_ATTRIBUTE_TYPE];

export const OPENPROJECT_NODE_TYPES:string[] = [...INLINE_NODE_TYPES, ...BLOCK_NODE_TYPES];

import { useWorkPackage } from '../../../hooks/useWorkPackage';
import type { WorkPackage } from '../../../openProjectTypes';
import { linkToWorkPackage } from '../../../services/openProjectApi/workPackages';
import { cachedWorkPackageSchema } from '../../../services/workPackageLoader';
import { formatWorkPackageId, spokenWorkPackageId } from '../../../utils/id';
import { BLOCK_WP_ATTRIBUTE_TYPE, INLINE_WP_ATTRIBUTE_TYPE } from '../../../utils/nodeTypes';
import type { AttributeKeyAliases } from '../Shared/attributes';
import type { AttributeSource, LoadedResource } from '../Shared/source';
import type { AttributeReference } from '../Shared/types';
import { lastChoice, rememberChoice } from './lastChoice';
import { WorkPackageAttributeValue } from './WorkPackageAttributeValue';
import { WorkPackagePicker } from './WorkPackagePicker';

interface WorkPackageAttributeNodeProps {
  wpid:string;
  displayId:string;
  attribute:string;
  display:string;
}

// As in the attribute macros, so a reference survives the deprecation of
// `version` and a change of the type to a milestone.
export const WORK_PACKAGE_KEY_ALIASES:AttributeKeyAliases = {
  version: 'targetVersions',
  startDate: 'date',
  dueDate: 'date',
};

// The stored displayId may be '' (the schema default), which `??` would keep.
export function referenceOf({ wpid, displayId, attribute, display }:WorkPackageAttributeNodeProps):AttributeReference {
  return { id: wpid, displayId: displayId || wpid, attribute, display };
}

function useWorkPackageResource(id:string | undefined):LoadedResource<WorkPackage> {
  const numericId = id !== undefined && /^\d+$/.test(id) ? Number(id) : undefined;
  const { workPackage, loading, unauthorized, error, retry } = useWorkPackage(numericId);

  return {
    resource: workPackage,
    schema: workPackage ? cachedWorkPackageSchema(workPackage) : undefined,
    loading,
    unauthorized,
    error: !!error || (id !== undefined && numericId === undefined),
    retry,
  };
}

export const workPackageAttributes:AttributeSource<WorkPackage> = {
  inlineType: INLINE_WP_ATTRIBUTE_TYPE,
  blockType: BLOCK_WP_ATTRIBUTE_TYPE,
  texts: {
    dialogTitle: 'workPackageAttribute.dialog.title',
    picker: 'workPackageAttribute.dialog.workPackage',
    pickFirst: 'workPackageAttribute.dialog.attributeDisabled',
    previewEmpty: 'workPackageAttribute.dialog.previewEmpty',
    loadFailed: 'workPackageAttribute.dialog.loadFailed',
    notAvailable: 'workPackageAttribute.dialog.notAvailable',
    menuAriaLabel: 'workPackageAttribute.options.menuAriaLabel',
    openAriaLabel: 'options.openAriaLabel',
    removeAriaLabel: 'workPackageAttribute.options.removeAriaLabel',
    selectedDescription: 'workPackageAttribute.options.selectedDescription',
    selectedValueDescription: 'workPackageAttribute.options.selectedValueDescription',
    unauthorized: 'unavailableWorkPackage.unauthorized.short_message',
    error: 'unavailableWorkPackage.error.short_message',
  },
  keyAliases: WORK_PACKAGE_KEY_ALIASES,
  propsOf: ({ id, displayId, attribute, display }) => ({ wpid: id, displayId, attribute, display }),

  useResource: useWorkPackageResource,
  idOf: (workPackage) => ({ id: String(workPackage.id), displayId: workPackage.displayId }),
  formatId: formatWorkPackageId,
  spokenId: spokenWorkPackageId,
  titleOf: (workPackage) => `${formatWorkPackageId(workPackage.displayId)} · ${workPackage.subject}`,
  linkTo: linkToWorkPackage,

  Picker: WorkPackagePicker,
  Value: WorkPackageAttributeValue,

  lastChoice,
  rememberChoice,
};

import type { WorkPackage } from '../../../openProjectTypes';
import { priorityColor, statusColor, typeColor, useColors } from '../../../services/colors';
import { WorkPackageType } from '../../WorkPackage/Shared/atoms';
import { EMPTY_VALUE } from '../Shared/attributes';
import { AttributeValue } from '../Shared/AttributeView';
import { AttributeValueText, Unbroken, ValueDot } from '../Shared/atoms';
import type { ReadyAttribute } from '../Shared/types';

export function WorkPackageAttributeValue({ resolved }:{ resolved:ReadyAttribute<WorkPackage> }) {
  const { resource: workPackage, attribute, value } = resolved;
  useColors();

  if (value === EMPTY_VALUE) return <AttributeValueText>{value}</AttributeValueText>;

  switch (attribute.key) {
    case 'type':
      return <WorkPackageType as="span" $compact $color={typeColor(workPackage)}>{value}</WorkPackageType>;
    case 'status':
    case 'priority': {
      const dotColor = attribute.key === 'status' ? statusColor(workPackage) : priorityColor(workPackage);
      return <AttributeValueText><Unbroken><ValueDot $color={dotColor} />{value}</Unbroken></AttributeValueText>;
    }
    default:
      return <AttributeValue resolved={resolved} />;
  }
}

import type { WorkPackage } from '../../../openProjectTypes';
import {
  typeColor,
  statusColor,
  statusBorderColor,
  statusTextColor,
  statusBackgroundColor,
} from '../../../services/colors';
import { InlineBaseXXS, InlineBaseXS, InlineBaseS } from './layouts';
import {
  WorkPackageId,
  WorkPackageType,
  WorkPackageStatus,
  WorkPackageTitleLink,
  workPackageLinkProps,
  WRAP_OPPORTUNITY,
} from '../Shared/atoms';
import { formatWorkPackageId } from '../../../utils/id';
import { PreviewIndicator } from './PreviewIndicator';
import type { MenuButtonProps } from '../../../utils/a11y';
import type { WorkPackagePreview } from '../../../hooks/useWorkPackagePreview';

const resolvedDisplayId = (wp:WorkPackage) => wp.displayId ?? String(wp.id);

const titleLinkProps = (wp:WorkPackage) => ({
  as: 'a' as const,
  ...workPackageLinkProps(resolvedDisplayId(wp)),
  $compact: true,
});

interface InlineWpProps {
  wp:WorkPackage;
  menuButton?:MenuButtonProps;
}

// XXS — "#ID"
export const InlineWpXXS = ({ wp, menuButton, preview }:InlineWpProps & { preview:WorkPackagePreview }) => (
  <InlineBaseXXS>
    <WorkPackageId as="span" $compact {...menuButton}>
      {formatWorkPackageId(resolvedDisplayId(wp))}
    </WorkPackageId>
    <PreviewIndicator preview={preview} displayId={resolvedDisplayId(wp)} />
  </InlineBaseXXS>
);

// XS — "#ID TYPE subject"
export const InlineWpXS = ({ wp, menuButton }:InlineWpProps) => (
  <InlineBaseXS>
    <WorkPackageId as="span" $compact {...menuButton}>{formatWorkPackageId(resolvedDisplayId(wp))}</WorkPackageId>
    {WRAP_OPPORTUNITY}
    {wp._links?.type?.title && (
      <WorkPackageType as="span" $compact $color={typeColor(wp)}>
        {wp._links.type.title}
      </WorkPackageType>
    )}
    {WRAP_OPPORTUNITY}
    <WorkPackageTitleLink {...titleLinkProps(wp)}>
      {wp.subject}
    </WorkPackageTitleLink>
  </InlineBaseXS>
);

// S — "#ID TYPE [Status] subject"
export const InlineWpS = ({ wp, menuButton }:InlineWpProps) => (
  <InlineBaseS>
    <WorkPackageId as="span" $compact {...menuButton}>{formatWorkPackageId(resolvedDisplayId(wp))}</WorkPackageId>
    {WRAP_OPPORTUNITY}
    {wp._links?.type?.title && (
      <WorkPackageType as="span" $compact $color={typeColor(wp)}>
        {wp._links.type.title}
      </WorkPackageType>
    )}
    {WRAP_OPPORTUNITY}
    {wp._links?.status?.title && (
      <WorkPackageStatus
        as="span"
        $baseColor={statusColor(wp)}
        $borderColor={statusBorderColor()}
        $textColor={statusTextColor()}
        $bgColor={statusBackgroundColor()}
      >
        {wp._links.status.title}
      </WorkPackageStatus>
    )}
    {WRAP_OPPORTUNITY}
    <WorkPackageTitleLink {...titleLinkProps(wp)}>
      {wp.subject}
    </WorkPackageTitleLink>
  </InlineBaseS>
);
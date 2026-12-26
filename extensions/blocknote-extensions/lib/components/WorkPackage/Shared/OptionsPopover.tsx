import { useTranslation } from 'react-i18next';
import type { WorkPackage } from '../../../openProjectTypes';
import { linkToWorkPackage } from '../../../services/openProjectApi/workPackages';
import { formatWorkPackageId } from '../../../utils/id';
import { OptionsPopover, type SizeGroup } from '../../Shared/OptionsMenu';
import type { BlockWpSize, InlineWpSize } from './types';

const INLINE_SIZE_OPTIONS:InlineWpSize[] = ['xxs', 'xs', 's'];
const BLOCK_SIZE_OPTIONS:BlockWpSize[] = ['m'];

export interface WpOptionsProps {
  wp?:WorkPackage;
  displayId?:string;
  currentSize?:InlineWpSize;
  currentBlockSize?:BlockWpSize;
  anchorEl?:HTMLElement | null;
  autoFocus?:boolean;
  onClose:() => void;
  onRestoreFocus?:() => void;
  onResize?:(size:InlineWpSize) => void;
  onRemove?:() => void;
  onConvertToBlock?:(size:BlockWpSize) => void;
  onConvertToInline?:(size:InlineWpSize) => void;
  onResizeBlock?:(size:BlockWpSize) => void;
}

export const WpOptionsPopover = ({
  wp,
  displayId,
  currentSize,
  currentBlockSize,
  onResize,
  onConvertToBlock,
  onConvertToInline,
  onResizeBlock,
  ...popoverProps
}:WpOptionsProps) => {
  const { t } = useTranslation();

  const isBlock = currentSize === undefined;
  const openId = wp?.displayId ?? displayId;
  const id = openId ? formatWorkPackageId(openId) : undefined;
  const activeSize = isBlock ? (currentBlockSize ?? 'm') : currentSize;
  const sizeLabel = t(`sizes.${activeSize}.label`);

  const sizeOption = (size:InlineWpSize | BlockWpSize, pick:() => void) => ({
    key: size,
    label: t(`sizes.${size}.label`),
    description: t(`sizes.${size}.desc`),
    pick,
  });

  const sizeGroups:SizeGroup[] = [
    {
      label: t('options.inlineSizeLabel'),
      options: INLINE_SIZE_OPTIONS.map((size) =>
        sizeOption(size, () => (isBlock ? onConvertToInline?.(size) : onResize?.(size)))),
    },
    {
      label: t('options.blockSizeLabel'),
      options: BLOCK_SIZE_OPTIONS.map((size) =>
        sizeOption(size, () => (isBlock ? onResizeBlock?.(size) : onConvertToBlock?.(size)))),
    },
  ];

  return (
    <OptionsPopover
      {...popoverProps}
      ariaLabel={id ? t('options.menuAriaLabel', { id }) : undefined}
      link={openId ? {
        href: linkToWorkPackage(openId),
        label: t('options.openWorkPackage', { id }),
        ariaLabel: t('options.openAriaLabel', { id }),
      } : undefined}
      activeSize={activeSize}
      sizeLabel={sizeLabel}
      changeSizeLabel={t('options.changeSize')}
      changeSizeAriaLabel={t('options.changeSizeAriaLabel', { size: sizeLabel })}
      sizeGroups={sizeGroups}
      removeAriaLabel={t('options.removeAriaLabel')}
    />
  );
};

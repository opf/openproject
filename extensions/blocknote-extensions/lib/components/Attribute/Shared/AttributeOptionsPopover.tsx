import { useTranslation } from 'react-i18next';
import { OptionsPopover } from '../../Shared/OptionsMenu';
import { ATTRIBUTE_DISPLAYS, type AttributeDisplay } from './display';
import { attributeIdentity } from './identity';
import type { AttributeSource } from './source';
import type { AttributeReference, AttributeResource, ResolvedAttribute } from './types';

export interface AttributeOptionsPopoverProps<Resource extends AttributeResource> {
  source:AttributeSource<Resource>;
  resolved:ResolvedAttribute<Resource>;
  reference:AttributeReference;
  active:AttributeDisplay;
  anchorEl:HTMLElement | null;
  autoFocus:boolean;
  onClose:() => void;
  onRestoreFocus:() => void;
  onPick:(display:AttributeDisplay) => void;
  onRemove:() => void;
}

export const AttributeOptionsPopover = <Resource extends AttributeResource>({
  source,
  resolved,
  reference,
  active,
  onPick,
  ...popoverProps
}:AttributeOptionsPopoverProps<Resource>) => {
  const { t } = useTranslation();

  const { displayId, attributeName } = attributeIdentity(source, resolved, reference);
  const id = source.formatId(displayId);
  const displayLabel = (display:AttributeDisplay) => t(`workPackageAttribute.display.${display}`);

  return (
    <OptionsPopover
      {...popoverProps}
      ariaLabel={t(source.texts.menuAriaLabel, { attribute: attributeName, id })}
      link={{
        href: source.linkTo(displayId),
        label: t('options.openWorkPackage', { id }),
        ariaLabel: t(source.texts.openAriaLabel, { id }),
      }}
      activeSize={active}
      sizeLabel={displayLabel(active)}
      changeSizeLabel={t('workPackageAttribute.options.changeDisplay')}
      changeSizeAriaLabel={t('workPackageAttribute.options.changeDisplayAriaLabel', { display: displayLabel(active) })}
      sizeGroups={[{
        label: t('workPackageAttribute.dialog.show'),
        options: ATTRIBUTE_DISPLAYS.map((display) => ({
          key: display,
          label: displayLabel(display),
          pick: () => onPick(display),
        })),
      }]}
      removeAriaLabel={t(source.texts.removeAriaLabel)}
    />
  );
};

import { useTranslation } from 'react-i18next';
import type { Project } from '../../../openProjectTypes';
import { WORKSPACES_ENDPOINT } from '../../../services/openProjectApi/projects';
import { projectIdFromHref } from '../../../utils/id';
import type { AllowedValue } from '../../Shared/options';
import { ProjectPicker } from '../../Shared/ProjectPicker';
import type { ResourcePickerProps } from '../Shared/source';

function projectOf({ href, label, identifier = '' }:AllowedValue):Project {
  return { id: Number(projectIdFromHref(href)), identifier, name: label, _links: { self: { href } } };
}

export const AttributeProjectPicker = ({ selected, onPick, ...pickerProps }:ResourcePickerProps<Project>) => {
  const { t } = useTranslation();

  return (
    <ProjectPicker
      {...pickerProps}
      href={WORKSPACES_ENDPOINT}
      value={selected?._links.self.href ?? ''}
      valueLabel={selected?.name}
      placeholder={t('createWorkPackage.projectPlaceholder')}
      onPick={(option) => onPick(projectOf(option))}
    />
  );
};

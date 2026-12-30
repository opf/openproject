import { useEffect, useMemo, useRef, useState } from 'react';
import { useTranslation } from 'react-i18next';
import { AlertIcon, HistoryIcon } from '@primer/octicons-react';
import { Modal, ModalBody } from '../../Shared/modal';
import { Button } from '../../Shared/Button';
import { AllowedValuesSelect } from '../../Shared/AllowedValuesSelect';
import {
  FieldHint,
  FieldLabel,
  FieldRow,
  Footer,
  RequiredMark,
} from '../../Shared/atoms';
import {
  findAttribute,
  listAttributes,
  sortByLabel,
  type Attribute,
} from './attributes';
import { ATTRIBUTE_DISPLAYS, DEFAULT_ATTRIBUTE_DISPLAY, type AttributeDisplay } from './display';
import type { AttributeSource } from './source';
import type { AttributeChoice, AttributeNodeKind, AttributeResource, ResolvedAttribute } from './types';
import { BlockAttributeView, AttributeView } from './AttributeView';
import { useAttributeValue } from './useAttribute';
import {
  AttributeSurface,
  AttributeFieldLabel,
  BlockPreview,
  DisabledControl,
  DisplayOption,
  DisplayOptions,
  LinkButton,
  PrefillNote,
  PreviewBox,
  PreviewLabel,
  PreviewPlaceholder,
} from './atoms';

const ATTRIBUTE_CONTROL_ID = 'op-bn-wp-attribute-select';
const RESOURCE_CONTROL_ID = 'op-bn-wp-attribute-work-package';
const DISPLAY_LABEL_ID = 'op-bn-wp-attribute-display';

const PREVIEW_EDITOR_VARIABLES = [
  '--bn-colors-editor-text',
  '--bn-colors-editor-background',
  '--bn-colors-highlights-gray-text',
];

const isOffered = (attribute:Attribute, offersLongText:boolean) => offersLongText || !attribute.block;

const AttributePreview = <Resource extends AttributeResource>({ source, resolved, attribute, display }:{
  source:AttributeSource<Resource>,
  resolved:ResolvedAttribute<Resource>,
  attribute:Attribute,
  display:AttributeDisplay,
}) => {
  const view = { source, resolved, display, reference: attribute.label };
  return attribute.block
    ? <BlockPreview><BlockAttributeView {...view} /></BlockPreview>
    : <AttributeSurface><AttributeView {...view} /></AttributeSurface>;
};

export interface InsertAttributeModalProps<Resource extends AttributeResource> {
  source:AttributeSource<Resource>;
  anchorEl?:HTMLElement | null;
  prefill?:AttributeChoice;
  // Long text needs the block spec, which an editor may not have registered.
  offersLongText:boolean;
  onInsert:(choice:AttributeChoice, kind:AttributeNodeKind) => void;
  onCancel:() => void;
}

export const InsertAttributeModal = <Resource extends AttributeResource>({
  source,
  anchorEl,
  prefill,
  offersLongText,
  onInsert,
  onCancel,
}:InsertAttributeModalProps<Resource>) => {
  const { t, i18n } = useTranslation();
  const panelRef = useRef<HTMLDivElement>(null);

  const [prefilled, setPrefilled] = useState(prefill);
  const [picked, setPicked] = useState<Resource | null>(null);
  const [attribute, setAttribute] = useState(prefill?.attribute ?? '');
  const [attributeLabel, setAttributeLabel] = useState(prefill?.attribute ?? '');
  const [display, setDisplay] = useState<AttributeDisplay>(prefill?.display ?? DEFAULT_ATTRIBUTE_DISPLAY);
  const [notice, setNotice] = useState<string | null>(null);
  const [touched, setTouched] = useState(false);

  const wantedId = picked ? source.idOf(picked).id : prefilled?.id;
  // Loaded even when picked: the schema comes with the loaded resource.
  const { resource: loaded, schema: loadedSchema, unauthorized, error, retry } = source.useResource(wantedId);
  // Until the load of another resource settles, the hook still holds the previous one.
  const loadedWanted = loaded && source.idOf(loaded).id === wantedId ? loaded : null;
  // A picker may know less of a resource than the resource loaded on its own.
  const resource = loadedWanted ?? picked;
  const schema = loadedWanted ? loadedSchema : undefined;
  const schemaError = unauthorized || error || (!!loadedWanted && !schema);
  // What was prefilled is nothing the user would miss.
  const isDirty = touched && (wantedId !== undefined || attribute !== '' || display !== DEFAULT_ATTRIBUTE_DISPLAY);
  const displayIdOfResource = resource ? source.formatId(source.idOf(resource).displayId) : '';

  const attributes = useMemo(
    () => (schema
      ? sortByLabel(listAttributes(schema).filter((option) => isOffered(option, offersLongText)), i18n.language)
      : []),
    [schema, offersLongText, i18n.language],
  );
  const found = schema && attribute ? findAttribute(schema, attribute, source.keyAliases) : undefined;
  const selected = found && isOffered(found, offersLongText) ? found : undefined;
  const value = useAttributeValue(resource, selected, display);
  const preview:ResolvedAttribute<Resource> | undefined = resource && selected
    ? (value.state === 'ready' ? { state: 'ready', resource, attribute: selected, value: value.value } : value)
    : undefined;

  useEffect(() => {
    if (!schema || !attribute || findAttribute(schema, attribute, source.keyAliases) || !resource) return;
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setNotice(t('workPackageAttribute.dialog.notAvailable', { attribute: attributeLabel, id: displayIdOfResource }));
    setAttribute('');
  }, [schema, attribute, attributeLabel, resource, displayIdOfResource, source, t]);

  const pickResource = (chosen:Resource) => {
    setTouched(true);
    setPicked(chosen);
    setNotice(null);
  };

  const deselectResource = () => {
    setTouched(true);
    setPrefilled(undefined);
    setPicked(null);
    setNotice(null);
  };

  const clearPrefill = () => {
    deselectResource();
    setAttribute('');
    setDisplay(DEFAULT_ATTRIBUTE_DISPLAY);
  };

  const insert = () => {
    if (!resource || !selected) return;
    onInsert({ ...source.idOf(resource), attribute: selected.reference, display }, selected.block ? 'block' : 'inline');
  };

  const attributeControl = resource && schema
    ? (
      <AllowedValuesSelect
        id={ATTRIBUTE_CONTROL_ID}
        label={t('workPackageAttribute.dialog.attribute')}
        options={attributes.map((option) => ({ href: option.reference, label: option.label }))}
        value={selected?.reference ?? ''}
        placeholder={t('workPackageAttribute.dialog.attributePlaceholder')}
        onChange={(reference) => {
          setTouched(true);
          setAttribute(reference);
          setAttributeLabel(attributes.find((option) => option.reference === reference)?.label ?? reference);
          setNotice(null);
        }}
      />
    )
    : (
      <DisabledControl
        id={ATTRIBUTE_CONTROL_ID}
        disabled
        readOnly
        placeholder={!resource
          ? t(source.texts.pickFirst)
          : t(schemaError ? 'workPackageAttribute.dialog.attributeUnavailable' : 'workPackageAttribute.dialog.attributeLoading')}
      />
    );

  return (
    <Modal
      anchorEl={anchorEl}
      carriedVariables={PREVIEW_EDITOR_VARIABLES}
      panelRef={panelRef}
      title={t(source.texts.dialogTitle)}
      dismissible={!isDirty}
      onCancel={onCancel}
    >
      <ModalBody>
        {prefilled && (
          <PrefillNote>
            <span>
              <HistoryIcon size={14} />
              {t('workPackageAttribute.dialog.prefilled')}
            </span>
            <LinkButton onClick={clearPrefill}>{t('createWorkPackage.clear')}</LinkButton>
          </PrefillNote>
        )}

        <FieldRow>
          <FieldLabel htmlFor={RESOURCE_CONTROL_ID}>
            {t(source.texts.picker)}
            <RequiredMark> *</RequiredMark>
          </FieldLabel>
          <source.Picker
            id={RESOURCE_CONTROL_ID}
            label={t(source.texts.picker)}
            selected={resource}
            autoFocus={!prefilled}
            onPick={pickResource}
            onDeselect={deselectResource}
          />
        </FieldRow>

        <FieldRow>
          <AttributeFieldLabel htmlFor={ATTRIBUTE_CONTROL_ID} $disabled={!resource}>
            {t('workPackageAttribute.dialog.attribute')}
            <RequiredMark> *</RequiredMark>
          </AttributeFieldLabel>
          {attributeControl}
          {resource && schemaError && (
            <FieldHint $error role="alert">
              <AlertIcon size={14} />
              <span>
                {t('workPackageAttribute.dialog.loadFailed', { id: displayIdOfResource })}{' '}
                <LinkButton onClick={retry}>{t('workPackageAttribute.dialog.retry')}</LinkButton>
              </span>
            </FieldHint>
          )}
          {notice && (
            <FieldHint role="status">
              <AlertIcon size={14} />
              <span>{notice}</span>
            </FieldHint>
          )}
        </FieldRow>

        <FieldRow>
          <FieldLabel as="div" id={DISPLAY_LABEL_ID}>
            {t('workPackageAttribute.dialog.show')}
          </FieldLabel>
          <DisplayOptions aria-labelledby={DISPLAY_LABEL_ID}>
            {ATTRIBUTE_DISPLAYS.map((option) => (
              <DisplayOption
                key={option}
                $active={display === option}
                aria-checked={display === option}
                onClick={() => {
                  setTouched(true);
                  setDisplay(option);
                }}
              >
                {t(`workPackageAttribute.display.${option}`)}
              </DisplayOption>
            ))}
          </DisplayOptions>
        </FieldRow>

        <PreviewLabel>{t('workPackageAttribute.dialog.preview')}</PreviewLabel>
        <PreviewBox data-testid="insert-attribute-preview">
          {preview && selected
            ? <AttributePreview source={source} resolved={preview} attribute={selected} display={display} />
            : <PreviewPlaceholder>{t(source.texts.previewEmpty)}</PreviewPlaceholder>}
        </PreviewBox>
      </ModalBody>

      <Footer>
        <Button type="button" onClick={onCancel}>{t('createWorkPackage.cancel')}</Button>
        <Button
          type="button"
          $primary
          disabled={!resource || !selected}
          onClick={insert}
        >
          {t('workPackageAttribute.dialog.insert')}
        </Button>
      </Footer>
    </Modal>
  );
};

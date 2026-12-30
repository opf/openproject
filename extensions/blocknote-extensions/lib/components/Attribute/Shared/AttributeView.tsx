import { Fragment } from 'react';
import { useTranslation } from 'react-i18next';
import { EMPTY_VALUE, formattedHtmlOf, isPrincipal, principalsOf } from './attributes';
import { normalizeDisplay } from './display';
import { unresolvedAttributeText } from './identity';
import type { AttributeSource } from './source';
import type { AttributeResource, ReadyAttribute, ResolvedAttribute } from './types';
import { PrincipalAvatar } from './PrincipalAvatar';
import {
  AttributeBlockBody,
  AttributeBlockTitle,
  AttributeLabelText,
  AttributeValueText,
  MutedText,
  Unbroken,
} from './atoms';

export function AttributeValue({ resolved }:{ resolved:ReadyAttribute }) {
  const { resource, attribute, value } = resolved;
  if (value === EMPTY_VALUE || !isPrincipal(attribute)) return <AttributeValueText>{value}</AttributeValueText>;

  return (
    <AttributeValueText>
      {principalsOf(resource, attribute).map((principal, index) => (
        // Keyed by who it is, so that another user does not inherit a loaded picture.
        <Fragment key={`${index}:${principal.href ?? principal.name}`}>
          {index > 0 && ', '}
          <Unbroken><PrincipalAvatar principal={principal} />{principal.name}</Unbroken>
        </Fragment>
      ))}
    </AttributeValueText>
  );
}

interface AttributeViewProps<Resource extends AttributeResource> {
  source:AttributeSource<Resource>;
  resolved:ResolvedAttribute<Resource>;
  display:string;
  reference:string;
}

export function AttributeView<Resource extends AttributeResource>({
  source,
  resolved,
  display,
  reference,
}:AttributeViewProps<Resource>) {
  const { t } = useTranslation();
  const { Value } = source;

  if (resolved.state !== 'ready') return <MutedText>{unresolvedAttributeText(t, source.texts, resolved, reference)}</MutedText>;

  const shown = normalizeDisplay(display);
  if (shown === 'label') return <AttributeLabelText>{resolved.attribute.label}</AttributeLabelText>;
  if (shown === 'value') return <Value resolved={resolved} />;
  return (
    <>
      <AttributeLabelText>{resolved.attribute.label}: </AttributeLabelText>
      <Value resolved={resolved} />
    </>
  );
}

// The HTML comes rendered and sanitized by OpenProject, as its own views show it.
export function BlockAttributeView<Resource extends AttributeResource>(props:AttributeViewProps<Resource>) {
  const { resolved, display } = props;
  if (resolved.state !== 'ready') return <AttributeView {...props} />;

  const shown = normalizeDisplay(display);
  const html = formattedHtmlOf(resolved.resource, resolved.attribute);
  return (
    <>
      {shown !== 'value' && <AttributeBlockTitle>{resolved.attribute.label}</AttributeBlockTitle>}
      {shown !== 'label' && (html
        ? <AttributeBlockBody dangerouslySetInnerHTML={{ __html: html }} />
        : <MutedText>{EMPTY_VALUE}</MutedText>)}
    </>
  );
}

import React from 'react';
import App from './App';

import mantineStyles from '@blocknote/mantine/style.css?url';
import { ShadowDomWrapper } from '../lib';
import { defineShadowEditorElement } from './shadowEditorElement';

defineShadowEditorElement('op-block-note', [mantineStyles], (mount) => React.createElement(
  ShadowDomWrapper,
  { target: mount },
  React.createElement(App)
));

import React from 'react';
import VanillaApp from './VanillaApp';

import mantineStyles from '@blocknote/mantine/style.css?url';
import mathStyles from '@blocknote/math-block/style.css?url';
import { defineShadowEditorElement } from './shadowEditorElement';

// No ShadowDomWrapper: it belongs to the OpenProject extensions, and this editor should show
// how plain BlockNote behaves in a shadow root.
defineShadowEditorElement('vanilla-block-note', [mantineStyles, mathStyles], () => React.createElement(VanillaApp));

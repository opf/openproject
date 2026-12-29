import type { ReactNode } from 'react';
import { createRoot, type Root } from 'react-dom/client';

export function defineShadowEditorElement(
  tagName:string,
  stylesheetUrls:string[],
  renderEditor:(mount:HTMLDivElement) => ReactNode,
) {
  if (customElements.get(tagName)) {
    return;
  }

  customElements.define(tagName, class extends HTMLElement {
    private mount:HTMLDivElement;
    private reactRoot:Root | null = null;

    constructor() {
      super();

      const shadowRoot = this.attachShadow({ mode: 'open' });
      this.mount = document.createElement('div');
      shadowRoot.appendChild(this.mount);

      stylesheetUrls.forEach((url) => {
        const link = document.createElement('link');
        link.rel = 'stylesheet';
        link.href = url;
        shadowRoot.appendChild(link);
      });
    }

    connectedCallback() {
      this.reactRoot = createRoot(this.mount);
      this.reactRoot.render(renderEditor(this.mount));
    }

    disconnectedCallback() {
      this.reactRoot?.unmount();
      this.reactRoot = null;
    }
  });
}

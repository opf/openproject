//-- copyright
// OpenProject is an open source project management software.
// Copyright (C) the OpenProject GmbH
//
// This program is free software; you can redistribute it and/or
// modify it under the terms of the GNU General Public License version 3.
//
// OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
// Copyright (C) 2006-2013 Jean-Philippe Lang
// Copyright (C) 2010-2013 the ChiliProject Team
//
// This program is free software; you can redistribute it and/or
// modify it under the terms of the GNU General Public License
// as published by the Free Software Foundation; either version 2
// of the License, or (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.gnu.org/licenses/>.
//
// See COPYRIGHT and LICENSE files for more details.
//++

import {
  createMathBlockConfig,
  createReactInlineMathSpec,
  createReactMathBlockSpec,
  mathInlineContentConfig,
} from "@blocknote/math-block";
import { describe, expect, test } from "vitest";
import * as Y from "yjs";
import { createEditor } from "../../src/extensions/openProjectApi";
import { mathBlockStaticSpec, mathInlineStaticSpec } from "../../src/mathSpecs";

async function storedMarkdown(blocks:unknown[]) {
  const editor = createEditor();
  const fragment = new Y.Doc().getXmlFragment("document-store");
  // @ts-expect-error BlockNote types are complicated
  editor.blocksToYXmlFragment(blocks, fragment);
  return editor.blocksToMarkdownLossy(editor.yXmlFragmentToBlocks(fragment));
}

describe("math", () => {
  test("stores a math block as a $$ block", async () => {
    const markdown = await storedMarkdown([
      { type: "mathBlock", content: "a^2 = \\sqrt{b^2 + c^2}" },
    ]);

    expect(markdown).toBe("$$\na^2 = \\sqrt{b^2 + c^2}\n$$\n");
  });

  test("stores inline math as a $ span", async () => {
    const markdown = await storedMarkdown([
      { type: "paragraph", content: ["Euler: ", { type: "math", content: "e^{i\\pi} + 1 = 0" }, "."] },
    ]);

    expect(markdown).toBe("Euler: $e^{i\\pi} + 1 = 0$.\n");
  });

  test("keeps invalid LaTeX in a math block", async () => {
    const markdown = await storedMarkdown([
      { type: "mathBlock", content: "\\frac{" },
    ]);

    expect(markdown).toBe("$$\n\\frac{\n$$\n");
  });

  test("keeps invalid LaTeX in inline math", async () => {
    const markdown = await storedMarkdown([
      { type: "paragraph", content: ["a ", { type: "math", content: "\\frac{" }, " b"] },
    ]);

    expect(markdown).toBe("a $\\frac{$ b\n");
  });
});

describe("math specs", () => {
  test("match the math block of @blocknote/math-block", () => {
    const { code, defining, isolating } = createReactMathBlockSpec().implementation.meta ?? {};

    expect(mathBlockStaticSpec().config).toEqual(createMathBlockConfig());
    expect(mathBlockStaticSpec().implementation.meta).toEqual({ code, defining, isolating });
  });

  test("match the inline math of @blocknote/math-block", () => {
    const { code } = createReactInlineMathSpec().implementation.meta ?? {};

    expect(mathInlineStaticSpec.config).toEqual(mathInlineContentConfig);
    expect(mathInlineStaticSpec.implementation.meta).toEqual({ code });
  });
});

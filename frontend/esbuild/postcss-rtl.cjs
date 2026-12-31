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

const postcss = require('postcss');
const rtlcss = require('rtlcss');

const RTL = ':where(:dir(rtl))';
const LTR = ':where(:dir(ltr))';

const DIRECTION_AWARE = /\[dir\b|:dir\(|\brtl\b|-rtl\b/;
const PSEUDO_ELEMENT = /::[\w-]+|:(?:before|after|first-line|first-letter)\b/;
const IGNORED_PROPS = new Set(['direction']);

function scopeSelector(selector, scope) {
  if (selector.trim() === ':host') {
    return `:host(${scope})`;
  }

  const lastCompound = selector.search(/[^\s>+~]+$/);
  const pseudo = selector.slice(Math.max(lastCompound, 0)).search(PSEUDO_ELEMENT);
  const index = pseudo < 0 ? selector.length : Math.max(lastCompound, 0) + pseudo;

  return `${selector.slice(0, index)}${scope}${selector.slice(index)}`;
}

function parseProperty(property) {
  const prop = property.replace(/^-(?:webkit|moz|ms|o)-/, '');

  if (/^(top|right|bottom|left)$/.test(prop)) return { family: 'inset', side: prop };

  const radius = /^border-(?:(top|bottom)-(left|right)-)?(?:.+-)?radius$/.exec(prop);
  if (radius) return { family: 'border-radius', side: radius[1] && `${radius[1]}-${radius[2]}` };

  const box = /^(inset|(?:scroll-)?(?:margin|padding)|border)(?:-(?:(top|right|bottom|left)|(?:inline|block)(?:-(?:start|end))?))?(?:-(.+))?$/.exec(prop);
  if (box) return { family: box[1], side: box[2], detail: box[3] };

  return { family: prop };
}

function overlaps(a, b) {
  if (a === 'all' || b === 'all') return true;

  const first = parseProperty(a);
  const second = parseProperty(b);
  const disjoint = (key) => first[key] && second[key] && first[key] !== second[key];

  if (first.family === second.family) return !disjoint('side') && !disjoint('detail');

  return !first.side && !second.side && !/^border/.test(first.family) && !/^border/.test(second.family)
    && (first.family.startsWith(`${second.family}-`) || second.family.startsWith(`${first.family}-`));
}

function mirror(declarations) {
  const root = postcss.root({ nodes: [postcss.rule({ selector: 'a', nodes: declarations.map((decl) => decl.clone()) })] });
  postcss([rtlcss()]).process(root, { from: undefined }).sync();

  return root.first.nodes;
}

function haveSameEffect(ltr, rtl) {
  const values = (declarations) => declarations.map((decl) => `${decl.prop}:${decl.value}:${decl.important}`);
  const orderMatters = ltr.some((decl, index) => ltr.slice(0, index).some((earlier) => overlaps(earlier.prop, decl.prop)));
  const [first, second] = [values(ltr), values(rtl)].map((list) => (orderMatters ? list : list.sort()));

  return first.join() === second.join();
}

// Keyframes cannot be scoped by :dir(), so right-to-left elements use a mirrored copy
function mirrorKeyframes(root) {
  const names = new Map();
  const originals = [];
  root.walkAtRules(/keyframes$/i, (keyframes) => { originals.push(keyframes); });

  originals.forEach((keyframes) => {
    const copy = keyframes.clone();
    copy.walkRules((step) => {
      const declarations = step.nodes.filter((node) => node.type === 'decl');
      const mirrored = mirror(declarations);
      if (!haveSameEffect(declarations, mirrored)) step.removeAll().append(mirrored);
    });
    if (copy.toString() === keyframes.toString()) return;

    names.set(keyframes.params, `${keyframes.params}-rtl`);
    copy.params = names.get(keyframes.params);
    keyframes.after(copy);
  });

  return names;
}

function directionalDeclarations(declarations, keyframes) {
  const mirrored = mirror(declarations);
  mirrored.forEach((decl) => {
    if (!/^(?:-\w+-)?animation(?:-name)?$/.test(decl.prop)) return;

    decl.value = decl.value.replace(/[\w-]+/g, (word) => keyframes.get(word) ?? word);
  });
  if (mirrored.length !== declarations.length) return null;

  const moved = [];
  declarations.forEach((decl, index) => {
    if (IGNORED_PROPS.has(decl.prop) || decl.prop.startsWith('--')) return;

    const changed = decl.prop !== mirrored[index].prop || decl.value !== mirrored[index].value;
    if (changed || moved.some(([earlier]) => overlaps(earlier.prop, decl.prop))) {
      moved.push([decl, mirrored[index]]);
    }
  });

  const ltr = moved.map(([decl]) => decl);
  const rtl = moved.map(([, decl]) => decl);

  return haveSameEffect(ltr, rtl) ? null : { ltr, rtl };
}

function declarationRuns(rule) {
  const runs = [[]];
  rule.nodes.forEach((node) => {
    if (node.type === 'decl') runs.at(-1).push(node);
    else if (node.type !== 'comment') runs.push([]);
  });

  return runs.filter((run) => run.length > 0);
}

function isInKeyframesOrDirectionAware(rule) {
  for (let node = rule; node && node.type !== 'root'; node = node.parent) {
    if (node.type === 'atrule' && /keyframes$/.test(node.name)) return true;
    if (node.type === 'rule' && DIRECTION_AWARE.test(node.selector)) return true;
  }
  return false;
}

function isStyleContainer(node) {
  if (node.type === 'rule') return true;
  if (node.type !== 'atrule' || !node.nodes) return false;

  for (let { parent } = node; parent; parent = parent.parent) {
    if (parent.type === 'rule') return true;
  }
  return false;
}

/**
 * Mirrors physical CSS (margin-left, float: right, ...) of application and vendor stylesheets for
 * right-to-left documents.
 *
 * Declarations that differ between both directions are moved out of their rule into two
 * siblings limited by :dir(). The scope adds no specificity and the siblings keep the position of
 * the original rule, so the cascade stays the same in both directions. Because :dir() resolves the
 * direction of the element itself, `dir="ltr"` islands and shadow roots work as expected.
 */
const plugin = ({ ignore = [] } = {}) => {
  const ignored = ignore.map((pattern) => new RegExp(pattern));

  return {
    postcssPlugin: 'openproject-rtl',
    OnceExit(root) {
      const file = root.source?.input?.file ?? '';
      if (ignored.some((pattern) => pattern.test(file))) return;

      const keyframes = mirrorKeyframes(root);

      root.walk((rule) => {
        if (!isStyleContainer(rule) || isInKeyframesOrDirectionAware(rule)) return;

        const nested = rule.type === 'atrule' || rule.nodes.some((node) => node.type === 'rule' || node.type === 'atrule');
        const selectors = nested ? ['&'] : rule.selectors;

        declarationRuns(rule).forEach((run) => {
          const directional = directionalDeclarations(run, keyframes);
          if (!directional) return;

          const { ltr, rtl } = directional;
          const siblings = [[LTR, ltr], [RTL, rtl]].map(([scope, nodes]) => postcss.rule({
            selectors: selectors.map((selector) => scopeSelector(selector, scope)),
            source: rule.source,
            nodes: nodes.map((decl) => decl.clone()),
          }));

          (nested ? run.at(-1) : rule).after(siblings);
          ltr.forEach((decl) => decl.remove());
        });
        if (rule.nodes.length === 0) rule.remove();
      });
    },
  };
};

plugin.postcss = true;

module.exports = plugin;

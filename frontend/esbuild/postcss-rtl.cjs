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

function propertyGroup(prop) {
  if (/^(left|right|inset)$/.test(prop)) return 'inset';

  return prop.replace(/^(border)-(?:top|bottom)-(?:left|right)-radius$/, '$1-radius')
    .replace(/-(left|right)(?=-|$)/, '')
    .replace(/^border-(width|style|color)$/, 'border')
    .replace(/^(background|transform|transition)-.*/, '$1');
}

function mirror(declarations) {
  const root = postcss.root({ nodes: [postcss.rule({ selector: 'a', nodes: declarations.map((decl) => decl.clone()) })] });
  postcss([rtlcss()]).process(root, { from: undefined }).sync();

  return root.first.nodes;
}

function effectiveValues(declarations) {
  return JSON.stringify(declarations.map((decl) => `${decl.prop}:${decl.value}:${decl.important}`).sort());
}

function isInKeyframesOrDirectionAware(rule) {
  for (let node = rule; node && node.type !== 'root'; node = node.parent) {
    if (node.type === 'atrule' && /keyframes$/.test(node.name)) return true;
    if (node.type === 'rule' && DIRECTION_AWARE.test(node.selector)) return true;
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

      root.walkRules((rule) => {
        if (isInKeyframesOrDirectionAware(rule)) return;

        const originals = rule.nodes.filter((node) => node.type === 'decl');
        const mirrored = mirror(originals);
        if (mirrored.length !== originals.length) return;

        const changedGroups = new Set();
        const moved = [];
        originals.forEach((decl, index) => {
          if (IGNORED_PROPS.has(decl.prop) || decl.prop.startsWith('--')) return;

          const group = propertyGroup(decl.prop);
          const changed = decl.prop !== mirrored[index].prop || decl.value !== mirrored[index].value;
          if (changed) changedGroups.add(group);
          if (changedGroups.has(group)) moved.push([decl, mirrored[index]]);
        });

        const ltr = moved.map(([decl]) => decl);
        const rtl = moved.map(([, decl]) => decl);
        if (moved.length === 0 || effectiveValues(ltr) === effectiveValues(rtl)) return;

        const nested = rule.nodes.some((node) => node.type === 'rule' || node.type === 'atrule');
        const selectors = nested ? ['&'] : rule.selectors;
        const siblings = [[LTR, ltr], [RTL, rtl]].map(([scope, nodes]) => postcss.rule({
          selectors: selectors.map((selector) => scopeSelector(selector, scope)),
          source: rule.source,
          nodes: nodes.map((decl) => decl.clone()),
        }));

        if (nested) {
          moved[0][0].before(siblings);
        } else {
          rule.after(siblings);
        }
        ltr.forEach((decl) => decl.remove());
        if (rule.nodes.length === 0) rule.remove();
      });
    },
  };
};

plugin.postcss = true;

module.exports = plugin;

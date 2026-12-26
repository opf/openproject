import i18n from '../services/i18n.ts';

export type SlashMenuFunction = 'link' | 'create' | 'attribute' | 'projectAttribute';

const aliases:Partial<Record<SlashMenuFunction, string[]>> = {};

export function getAliases(functionName:SlashMenuFunction = 'link'):string[] {
  return aliases[functionName] ?? (aliases[functionName] = calculateAliases(functionName));
}

i18n.on('languageChanged', () => {
  delete aliases.link;
  delete aliases.create;
  delete aliases.attribute;
  delete aliases.projectAttribute;
});

function calculateAliases(functionName:SlashMenuFunction):string[] {
  const combinations:string[] = [];

  for (const namespace of namespaces()) {
    for (const objectType of objectTypes(functionName)) {
      for (const name of functionNames(functionName)) {
        combinations.push(`${namespace} ${objectType} ${name}`);
        combinations.push(`${namespace} ${name} ${objectType}`);
        combinations.push(`${objectType} ${namespace} ${name}`);
        combinations.push(`${objectType} ${name} ${namespace}`);
        combinations.push(`${name} ${namespace} ${objectType}`);
        combinations.push(`${name} ${objectType} ${namespace}`);
      }
    }
  }

  return functionName === 'attribute'
    ? combinations.filter((alias) => !matchesProjectAttribute(alias))
    : combinations;
}

// The menu matches any part of an alias, so "openproject attribute wp" would also answer to "project attribute".
function matchesProjectAttribute(alias:string):boolean {
  return [...functionNames('attribute')].some((name) => alias.includes(`project ${name}`));
}

function namespaces() {
  return ['openproject', 'op'];
}

function objectTypes(functionName:SlashMenuFunction) {
  if (functionName === 'projectAttribute') return new Set(['project', i18n.t('slashMenu.aliases.project')]);

  const types = new Set<string>();
  types.add('wp');
  types.add('work package');
  types.add('workpackage');
  types.add(i18n.t('slashMenu.aliases.workpackage'));
  types.add(i18n.t('slashMenu.aliases.work package'));
  types.add(i18n.t('slashMenu.aliases.wp'));

  return types;
}

function functionNames(functionName:SlashMenuFunction) {
  const name = functionName === 'projectAttribute' ? 'attribute' : functionName;
  const names = new Set<string>();
  names.add(name);
  names.add(i18n.t(`slashMenu.aliases.${name}`));

  return names;
}

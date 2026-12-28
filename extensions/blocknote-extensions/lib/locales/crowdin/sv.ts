export const en = {
  translation: {
    'slashMenu': {
      'title': "Länka befintligt arbetspaket",
      'subtext': "Lägg till en dynamisk länk till ett enskilt arbetspaket",
      'create': {
        'title': "Skapa nytt arbetspaket",
        'subtext': "Skapa ett arbetspaket och länka det här"
      },
      'aliases': {
        'workpackage': "arbetspaket",
        'work package': "arbetspaket",
        'wp': "ap",
        'link': "länk",
        'create': "skapa",
        'attribute': "attribut"
      },
      'attribute': {
        'title': "Arbetspaketattribut",
        'subtext': "Infoga ett dynamiskt attribut eller anpassat fält"
      }
    },
    'formattingToolbar': {
      'createWorkPackage': "Skapa arbetspaket"
    },
    'createWorkPackage': {
      'title': "Skapa nytt arbetspaket",
      'close': "Stäng",
      'cancel': "Avbryt",
      'create': "Skapa",
      'creating': "Skapar …",
      'selectPlaceholder': "Välj …",
      'searchPlaceholder': "Skriv för att söka …",
      'loading': "Läser in …",
      'noResults': "Inga resultat",
      'filterBy': "Filtrera listan",
      'allValues': "Alla",
      'favorites': "Favoriter",
      'clear': "Rensa",
      'deselect': "Ta bort markering",
      'removeValue': "Ta bort {{value}}",
      'openOptions': "Visa alternativ",
      'closeOptions': "Dölj alternativ",
      'subjectPlaceholder': "Ange ämne här",
      'subjectClipped': "Den markerade texten var för lång och har kortats till de första {{limit}} tecknen.",
      'projectPlaceholder': "Välj ett projekt …",
      'loadFailed': "Formuläret för arbetspaketet kunde inte läsas in: {{message}}",
      'notAllowed': "Du har inte behörighet att skapa arbetspaket.",
      'validationFailed': "Rätta de markerade fälten nedan.",
      'requiredField': "Det här fältet är obligatoriskt.",
      'notANumber': "Ange ett tal.",
      'notAWholeNumber': "Ange ett heltal utan decimaltecken.",
      'unsupportedField': "”{{field}}” kan inte anges här.",
      'unsupportedRequired': "Det här arbetspaketet kräver ett fält som inte kan anges här.",
      'createInOpenProject': "Skapa det i OpenProject"
    },
    'search': {
      'label': "Länka befintligt arbetspaket",
      'placeholder': "Sök efter arbetspaketets ID eller ämne",
      'dropdownAriaLabel': "Sökresultat för arbetspaket",
      'noResults': "Inga resultat",
      'error': "Fel. Innehållet kunde inte läsas in.",
      'createWorkPackage': "Skapa nytt arbetspaket"
    },
    'unavailableWorkPackage': {
      'loading': {
        'header': "Läser in",
        'message': "Vänta"
      },
      'unauthorized': {
        'header': "Länkat arbetspaket är inte tillgängligt",
        'message': "Du har inte behörighet att se detta",
        'short_message': "Arbetspaketet är inte tillgängligt: behörighet saknas"
      },
      'error': {
        'header': "Fel",
        'message': "Arbetspaketet kunde inte läsas in",
        'short_message': "Inte tillgängligt: fel"
      }
    },
    'options': {
      'openInNewTab': "Öppna i ny flik",
      'openWorkPackage': "Öppna {{id}}",
      'changeSize': "Ändra storlek",
      'changeSizeAriaLabel': "Ändra storlek: {{size}}",
      'menuAriaLabel': "Alternativ för arbetspaket {{id}}",
      'selectedAnnouncement': "{{description}}. Tryck på Retur för att öppna alternativen.",
      'remove': "Ta bort",
      'removeAriaLabel': "Ta bort arbetspaket",
      'openAriaLabel': "Öppna arbetspaket {{id}} i en ny flik",
      'inlineSizeLabel': "Storlek i textriktningen",
      'blockSizeLabel': "Storlek i blockriktningen",
      'chipAriaLabel': "Arbetspaket {{id}}",
      'idDash': "bindestreck"
    },
    'preview': {
      'showAriaLabel': "Visa detaljer för arbetspaket {{id}}"
    },
    'sizes': {
      'xxs': {
        'label': "Minimal",
        'desc': "Identifierare"
      },
      'xs': {
        'label': "Kompakt",
        'desc': "Typ, identifierare, ämne"
      },
      's': {
        'label': "Normal",
        'desc': "Status, typ, identifierare, ämne"
      },
      'm': {
        'label': "Kompakt kort",
        'desc': "Status, typ, identifierare, ämne"
      },
      'l': {
        'label': "Normalt kort",
        'desc': "Identifierare, ämne, typ, status, överordnat objekt, projekt"
      },
      'xl': {
        'label': "Fullständigt kort",
        'desc': "Identifierare, ämne, typ, status, överordnat objekt, projekt, beskrivning"
      }
    },
    'hashMenu': {
      'typeToSearch': "Skriv för att söka efter arbetspaket …"
    },
    'spinner': {
      'ariaLabel': "Läser in"
    },
    'workPackageAttribute': {
      'missing': "{{attribute}} är inte tillgängligt",
      'yes': "Ja",
      'no': "Nej",
      'days_one': "{{count}} dag",
      'days_other': "{{count}} dagar",
      'display': {
        'label': "Etikett",
        'value': "Värde",
        'both': "Etikett + värde"
      },
      'options': {
        'menuAriaLabel': "Alternativ för attributet {{attribute}} i arbetspaket {{id}}",
        'removeAriaLabel': "Ta bort attribut från arbetspaketet",
        'selectedDescription': "{{attribute}} för arbetspaket {{id}}",
        'selectedValueDescription': "{{attribute}} för arbetspaket {{id}}: {{value}}"
      },
      'dialog': {
        'title': "Infoga arbetspaketattribut",
        'workPackage': "Arbetspaket",
        'attribute': "Attribut",
        'attributePlaceholder': "Välj ett attribut …",
        'attributeDisabled': "Välj ett arbetspaket först",
        'attributeLoading': "Läser in attribut …",
        'attributeUnavailable': "Attributen är inte tillgängliga",
        'loadFailed': "Attributen för {{id}} kunde inte läsas in.",
        'retry': "Försök igen",
        'prefilled': "Förifyllt med ditt senaste val",
        'notAvailable': "”{{attribute}}” är inte tillgängligt för {{id}}. Välj ett annat attribut.",
        'show': "Visa",
        'preview': "Förhandsgranska",
        'previewEmpty': "Välj ett arbetspaket och ett attribut",
        'insert': "Infoga"
      }
    }
  }
};
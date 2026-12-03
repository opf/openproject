export const en = {
  translation: {
    'slashMenu': {
      'title': "Lier un lot de travaux existant",
      'subtext': "Ajouter un lien dynamique vers un seul lot de travaux",
      'create': {
        'title': "Créer un nouveau lot de travaux",
        'subtext': "Créer un lot de travaux et le lier ici"
      },
      'aliases': {
        'workpackage': "lotdetravaux",
        'work package': "lot de travaux",
        'wp': "lt",
        'link': "lien",
        'create': "créer",
        'attribute': "attribut"
      },
      'attribute': {
        'title': "Attribut de lot de travaux",
        'subtext': "Insérer un attribut dynamique ou un champ personnalisé"
      }
    },
    'formattingToolbar': {
      'createWorkPackage': "Créer un lot de travaux"
    },
    'createWorkPackage': {
      'title': "Créer un nouveau lot de travaux",
      'close': "Fermer",
      'cancel': "Annuler",
      'create': "Créer",
      'creating': "Création en cours...",
      'selectPlaceholder': "Veuillez sélectionner...",
      'searchPlaceholder': "Saisir pour rechercher...",
      'loading': "Chargement...",
      'noResults': "Aucun résultat",
      'filterBy': "Filtrer la liste",
      'allValues': "Tous",
      'favorites': "Favoris",
      'clear': "Effacer",
      'deselect': "Retirer la sélection",
      'removeValue': "Retirer {{value}}",
      'openOptions': "Afficher les options",
      'closeOptions': "Masquer les options",
      'subjectPlaceholder': "Saisir l'objet ici",
      'subjectClipped': "Le texte sélectionné était trop long et a été raccourci aux {{limit}} premiers caractères.",
      'projectPlaceholder': "Sélectionner un projet...",
      'loadFailed': "Le formulaire du lot de travaux n'a pas pu être chargé : {{message}}",
      'notAllowed': "Vous n'avez pas l'autorisation de créer des lots de travaux.",
      'validationFailed': "Veuillez corriger les champs en surbrillance ci-dessous.",
      'requiredField': "Ce champ est obligatoire.",
      'notANumber': "Veuillez saisir un nombre.",
      'notAWholeNumber': "Veuillez saisir un nombre entier, sans séparateur décimal.",
      'unsupportedField': "Le champ « {{field}} » ne peut pas être défini ici.",
      'unsupportedRequired': "Ce lot de travaux nécessite un champ qui ne peut pas être défini ici.",
      'createInOpenProject': "Le créer dans OpenProject"
    },
    'search': {
      'label': "Lier un lot de travaux existant",
      'placeholder': "Rechercher un lot de travaux par ID ou par objet",
      'dropdownAriaLabel': "Résultats de la recherche de lots de travaux",
      'noResults': "Aucun résultat",
      'error': "Erreur. Impossible de charger le contenu.",
      'createWorkPackage': "Créer un nouveau lot de travaux"
    },
    'unavailableWorkPackage': {
      'loading': {
        'header': "Chargement",
        'message': "Veuillez patienter"
      },
      'unauthorized': {
        'header': "Le lot de travaux lié n'est pas disponible",
        'message': "Vous n'avez pas l'autorisation de voir ce contenu",
        'short_message': "Lot de travaux indisponible : autorisation manquante"
      },
      'error': {
        'header': "Erreur",
        'message': "Impossible de charger le lot de travaux",
        'short_message': "Indisponible : erreur"
      }
    },
    'options': {
      'openInNewTab': "Ouvrir dans un nouvel onglet",
      'openWorkPackage': "Ouvrir {{id}}",
      'changeSize': "Modifier la taille",
      'changeSizeAriaLabel': "Modifier la taille : {{size}}",
      'menuAriaLabel': "Options du lot de travaux {{id}}",
      'selectedAnnouncement': "{{description}}. Appuyez sur Entrée pour ouvrir ses options.",
      'remove': "Retirer",
      'removeAriaLabel': "Retirer le lot de travaux",
      'openAriaLabel': "Ouvrir le lot de travaux {{id}} dans un nouvel onglet",
      'inlineSizeLabel': "Taille en ligne",
      'blockSizeLabel': "Taille de bloc",
      'chipAriaLabel': "Lot de travaux {{id}}",
      'idDash': "tiret"
    },
    'preview': {
      'showAriaLabel': "Afficher les détails du lot de travaux {{id}}"
    },
    'sizes': {
      'xxs': {
        'label': "Très petit",
        'desc': "Identifiant"
      },
      'xs': {
        'label': 'Compact',
        'desc': "Type, identifiant, objet"
      },
      's': {
        'label': "Normale",
        'desc': "Statut, type, identifiant, objet"
      },
      'm': {
        'label': "Carte compacte",
        'desc': "Statut, type, identifiant, objet"
      },
      'l': {
        'label': "Carte standard",
        'desc': "Identifiant, objet, type, statut, parent, projet"
      },
      'xl': {
        'label': "Carte complète",
        'desc': "Identifiant, objet, type, statut, parent, projet, description"
      }
    },
    'hashMenu': {
      'typeToSearch': "Saisir pour rechercher des lots de travaux..."
    },
    'spinner': {
      'ariaLabel': "Chargement"
    },
    'workPackageAttribute': {
      'missing': "{{attribute}} indisponible",
      'yes': "Oui",
      'no': "Non",
      'days_one': "{{count}} jour",
      'days_other': "{{count}} jours",
      'display': {
        'label': "Libellé",
        'value': "Valeur",
        'both': "Libellé + valeur"
      },
      'options': {
        'menuAriaLabel': "Options de l'attribut {{attribute}} du lot de travaux {{id}}",
        'removeAriaLabel': "Retirer l'attribut du lot de travaux",
        'selectedDescription': "{{attribute}} du lot de travaux {{id}}",
        'selectedValueDescription': "{{attribute}} du lot de travaux {{id}} : {{value}}"
      },
      'dialog': {
        'title': "Insérer un attribut de lot de travaux",
        'workPackage': "Lot de travaux",
        'attribute': "Attribut",
        'attributePlaceholder': "Sélectionner un attribut...",
        'attributeDisabled': "Sélectionnez d'abord un lot de travaux",
        'attributeLoading': "Chargement des attributs...",
        'attributeUnavailable': "Attributs indisponibles",
        'loadFailed': "Les attributs de {{id}} n'ont pas pu être chargés.",
        'retry': "Réessayer",
        'prefilled': "Prérempli avec votre dernière sélection",
        'notAvailable': "L'attribut « {{attribute}} » n'est pas disponible pour {{id}}. Choisissez un autre attribut.",
        'show': "Afficher",
        'preview': "Aperçu",
        'previewEmpty': "Choisissez un lot de travaux et un attribut",
        'insert': "Insérer"
      }
    }
  }
};
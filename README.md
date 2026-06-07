# Keobiz : Épreuve Technique Salesforce

**Auteur** : Monir EL OUARROUDI
**Date** : 06/06/2026  
**Technologie** : Salesforce Apex (API version 66.0)

---

## Contexte

Ce projet répond à l'épreuve technique Salesforce proposée par Keobiz.  
L'objectif est de mettre en place une automatisation Apex déclenchée lors de l'annulation de la mission d'une entreprise (`Account`), avec les actions suivantes :

- **a)** Enregistrer la date d'annulation sur l'Account
- **b)** Désactiver les contacts dont toutes les entreprises sont annulées
- **c)** Synchroniser le statut des contacts via une API externe

---

## Architecture des fichiers

```
force-app/main/default/
├── triggers/
│   ├── AccountTrigger.trigger                        # Point d'entrée
│   └── AccountTrigger.trigger-meta.xml
│
├── classes/
│   ├── AccountTriggerHandler.cls                     # Orchestration
│   ├── AccountTriggerHandler.cls-meta.xml
│   │
│   ├── MissionService.cls                            # Logique métier
│   ├── MissionService.cls-meta.xml
│   │
│   ├── ContactSyncCallout.cls                        # Callout API externe
│   ├── ContactSyncCallout.cls-meta.xml
│   │
│   ├── AccountTriggerHandlerTest.cls                 # Tests trigger + handler
│   ├── AccountTriggerHandlerTest.cls-meta.xml
│   │
│   ├── MissionServiceTest.cls                        # Tests logique métier
│   ├── MissionServiceTest.cls-meta.xml
│   │
│   ├── ContactSyncCalloutTest.cls                    # Tests callout HTTP
│   └── ContactSyncCalloutTest.cls-meta.xml
│
├── objects/
│   ├── Account/fields/
│   │   ├── MissionStatus__c.field-meta.xml           # Picklist active/canceled
│   │   └── MissionCanceledDate__c.field-meta.xml     # Date d'annulation
│   └── Contact/fields/
│       └── IsActive__c.field-meta.xml                # Statut d'activité contact
│
├── customMetadata/
│   └── API_Config__mdt.Lambda_Sync.md-meta.xml       # Token API
│
└── namedCredentials/
    └── Lambda_Sync_API.namedCredential-meta.xml      # URL API externe
```

---

## Flux d'exécution

```
Account.MissionStatus__c -> "canceled"
        │
        ▼
AccountTrigger.trigger          (after update)
        │
        ▼
AccountTriggerHandler.cls       Détecte les annulations (old vs new)
        │
        ▼
MissionService.cls
  ├── Étape A : MissionCanceledDate__c = Date.today()
  ├── Étape B : Vérifie toutes les ACR du contact
  │             Si toutes les entreprises = canceled -> IsActive__c = false
  └── Étape C : Appelle ContactSyncCallout
        │
        ▼
ContactSyncCallout.cls          @future(callout=true)
        │
        ▼
API Lambda AWS                  PATCH [{id, is_active}]
```

---

## Champs custom créés

| Objet   | Champ                  | Type     | Description                          |
|---------|------------------------|----------|--------------------------------------|
| Account | `MissionStatus__c`     | Picklist | Valeurs : `active` / `canceled`      |
| Account | `MissionCanceledDate__c` | Date   | Date d'annulation de la mission      |
| Contact | `IsActive__c`          | Checkbox | Statut d'activité du contact         |

---

## Prérequis avant déploiement

### 1. Activer AccountContactRelation

Dans Setup -> **Account Settings** -> cocher :  
`Allow users to relate a contact to multiple accounts`

### 2. Créer le Named Credential

Dans Setup -> **Named Credentials** -> New Legacy :

| Champ              | Valeur                                                                 |
|--------------------|------------------------------------------------------------------------|
| Label              | Lambda Sync API                                                        |
| Name               | Lambda_Sync_API                                                        |
| URL                | https://fxyozmgb2xs5iogcheotxi6hoa0jdhiz.lambda-url.eu-central-1.on.aws |
| Identity Type      | Anonymous                                                              |
| Auth Protocol      | No Authentication                                                      |

### 3. Créer la Custom Metadata

Dans Setup -> **Custom Metadata Types** -> `API_Config__mdt` -> Manage Records -> New :

| Champ           | Valeur                  |
|-----------------|-------------------------|
| Label           | Lambda Sync             |
| DeveloperName   | Lambda_Sync             |
| Endpoint__c     | *(URL de l'API)*        |
| Auth_Token__c   | salesforceAuthToken     |

---

## Déploiement

Dans VS Code, clic droit sur le dossier `force-app/main/default` 
dans l'explorateur de fichiers -> **Deploy This Source to Org**

Pour un fichier spécifique, clic droit sur le fichier -> **Deploy This Source to Org**

---

## Tests unitaires

Les tests sont exécutés depuis la **Developer Console** de Salesforce :

1. Icône engrenage -> **Developer Console**
2. Menu **Test** -> **New Run**
3. Ajouter les trois classes : `AccountTriggerHandlerTest`, 
   `MissionServiceTest`, `ContactSyncCalloutTest`
4. Cliquer sur **Run**

Pour voir le code coverage : **Test** -> **Code Coverage** -> **All Classes**

### Résultats obtenus

| Classe                      | Couverture | Lignes |
|-----------------------------|------------|--------|
| AccountTrigger              | 100%       | 1/1    |
| AccountTriggerHandler       | 100%       | 14/14  |
| ContactSyncCallout          | 100%       | 25/25  |
| MissionService              | 100%       | 34/34  |
| **Overall**                 | **100%**   |        |

---

## Choix techniques

### Pattern Trigger Handler

Le trigger `AccountTrigger` ne contient aucune logique métier.  
Toute l'orchestration est déléguée à `AccountTriggerHandler`.

**Pourquoi ?**
- Le code devient **testable unitairement** sans passer par le trigger
- Si on doit ajouter un événement (`before update`, `after insert`), on étend le handler sans toucher au trigger
- Respecte le principe de responsabilité unique (SRP)

---

### `@future(callout=true)` plutôt que `Queueable`

Pour le callout HTTP, j'ai choisi `@future(callout=true)` plutôt que l'interface `Queueable`.

**Pourquoi `@future` suffit ici ?**

| Critère                        | `@future`         | `Queueable`              |
|--------------------------------|-------------------|--------------------------|
| Complexité d'implémentation    | Très simple       | Plus verbeux             |
| Passage de paramètres          | Types primitifs   | Objets complexes         |
| Chaînage de jobs               | Non               | Oui                      |
| Monitoring dans Setup          | Limité            | Complet                  |
| Besoin pour cet exercice       | ✅ Suffisant      | Surdimensionné           |

Dans notre cas, on passe uniquement un `Set<Id>` (type primitif supporté par `@future`),  
il n'y a pas de chaînage de jobs nécessaire, et la logique du callout est simple.  
`@future` est donc le choix **le plus adapté et le plus lisible** pour ce cas d'usage.

> En production, si le callout devait être rejoué en cas d'échec, surveiller via le monitoring  
> ou chaîner des actions supplémentaires, on opterait pour `Queueable` ou `Schedulable`.

---

### Named Credential plutôt que Remote Site Settings

Pour autoriser l'appel à l'API externe, j'ai choisi un **Named Credential** plutôt qu'un simple `Remote Site Settings`.

**Pourquoi ?**

| Critère                        | Remote Site Settings  | Named Credential              |
|--------------------------------|-----------------------|-------------------------------|
| Autorise l'URL                 | ✅ Oui               | ✅ Oui                        |
| Stocke les credentials         | ❌ Non               | ✅ Oui                        |
| URL en dur dans le code        | ✅ Obligatoire       | ❌ Jamais (`callout:NomNC`)   |
| Modifiable sans redéployer     | ❌ Non               | ✅ Oui                        |
| Sécurité                       | Basique              | Renforcée                     |

Avec le Named Credential, le code contient `callout:Lambda_Sync_API` au lieu de l'URL complète.  
Si l'URL change demain, on la modifie uniquement dans Setup : **zéro modification de code, zéro redéploiement**.

---

### Custom Metadata plutôt que Custom Setting

Pour stocker le token d'authentification, j'ai utilisé une **Custom Metadata Type** plutôt qu'un `Custom Setting`.

**Pourquoi ?**

| Critère                        | Custom Setting        | Custom Metadata               |
|--------------------------------|-----------------------|-------------------------------|
| Déployable via SFDX            | ❌ Non               | ✅ Oui                        |
| Inclus dans les packages       | ❌ Non               | ✅ Oui                        |
| Accessible en Apex             | ✅ Oui               | ✅ Oui                        |
| Modifiable sans redéployer     | ✅ Oui               | ✅ Oui                        |

La Custom Metadata est **déployable avec le code source** via SFDX, ce qui garantit que  
l'environnement cible dispose de la configuration dès le déploiement.

> ⚠️ Note de sécurité : Dans un environnement de production, le token  
> `Auth_Token__c` serait géré via un coffre-fort de secrets (ex: AWS Secrets Manager)  
> et jamais stocké en clair dans les métadonnées. Dans le cadre de ce test technique,  
> le token étant fourni publiquement dans l'énoncé, ce stockage est acceptable.

---

## Bonnes pratiques appliquées

- **Bulk-safe** : aucun SOQL dans les boucles, tout le code supporte 200 records simultanément
- **Pattern Trigger Handler** : trigger vide de toute logique métier
- **DML minimal** : mise à jour uniquement des champs nécessaires (`Id` + champ modifié)
- **Guard clauses** : retours anticipés si les listes sont vides pour éviter des traitements inutiles
- **Gestion des erreurs** : chaque code retour API (200, 400, 401, 404) est géré explicitement
- **Pas de secrets en dur** : URL via Named Credential, token via Custom Metadata
- **100% de code coverage** : tous les scénarios métier sont couverts par les tests
- **Documentation** : chaque classe et méthode documentée avec `@description`, `@author`, `@param`
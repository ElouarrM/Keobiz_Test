/**
 * @description Service métier responsable du traitement des missions annulées.
 *              Gère la mise à jour de la date d'annulation, la désactivation
 *              des contacts dont toutes les entreprises sont annulées,
 *              et déclenche la synchronisation via l'API externe.
 *
 * @author      Monir EL OUARROUDI
 * @date        2026-06-06
 *
 * Logique principale :
 *   a) MissionCanceledDate__c = date du jour pour chaque Account annulé
 *   b) Si toutes les entreprises d'un Contact sont annulées -> IsActive__c = false
 *   c) Déclenche ContactSyncCallout pour synchroniser les contacts désactivés
 *
 * Bonnes pratiques appliquées :
 *   - Aucun SOQL dans les boucles (bulk-safe, 200 accounts)
 *   - Mise à jour DML avec champs minimaux uniquement
 *   - Retour anticipé si aucun contact concerné
 */
public class MissionService {

    /**
     * @description Point d'entrée principal appelé par AccountTriggerHandler.
     *              Traite la liste des Accounts dont MissionStatus__c
     *              vient de passer à "canceled".
     *
     * @param canceledAccounts Liste des Accounts annulés détectés par le trigger
     */
    public static void processCanceledAccounts(List<Account> canceledAccounts) {

        // ─────────────────────────────────────────────
        // ÉTAPE A : Mettre à jour MissionCanceledDate__c
        // On crée de nouveaux objets Account avec uniquement Id + date
        // pour éviter d'écraser d'autres champs par erreur
        // ─────────────────────────────────────────────
        List<Account> accountsToUpdate = new List<Account>();
        for (Account acc : canceledAccounts) {
            accountsToUpdate.add(new Account(
                Id = acc.Id,
                MissionCanceledDate__c = Date.today()
            ));
        }
        update accountsToUpdate;

        // ─────────────────────────────────────────────
        // ÉTAPE B : Identifier les contacts concernés
        // On collecte les IDs des accounts annulés pour la requête SOQL
        // ─────────────────────────────────────────────
        Set<Id> canceledAccountIds = new Set<Id>();
        for (Account acc : canceledAccounts) {
            canceledAccountIds.add(acc.Id);
        }

        // Récupérer tous les contacts liés aux accounts annulés
        List<AccountContactRelation> relations = [
            SELECT ContactId
            FROM AccountContactRelation
            WHERE AccountId IN :canceledAccountIds
        ];

        // Si aucun contact lié -> rien à faire, on sort
        if (relations.isEmpty()) return;

        Set<Id> contactIds = new Set<Id>();
        for (AccountContactRelation acr : relations) {
            contactIds.add(acr.ContactId);
        }

        // ─────────────────────────────────────────────
        // ÉTAPE B (suite) : Vérifier TOUTES les entreprises de ces contacts
        // On ne peut pas se baser uniquement sur les accounts annulés,
        // un contact peut avoir d'autres entreprises encore actives
        // ─────────────────────────────────────────────
        List<AccountContactRelation> allRelations = [
            SELECT ContactId, Account.MissionStatus__c
            FROM AccountContactRelation
            WHERE ContactId IN :contactIds
        ];

        // On part du principe que tous les contacts sont à désactiver (true)
        // puis on repasse à false dès qu'on trouve une entreprise encore active
        Map<Id, Boolean> contactAllCanceled = new Map<Id, Boolean>();
        for (Id cId : contactIds) {
            contactAllCanceled.put(cId, true);
        }

        for (AccountContactRelation acr : allRelations) {
            if (acr.Account.MissionStatus__c != 'canceled') {
                // Ce contact a encore au moins une entreprise active
                contactAllCanceled.put(acr.ContactId, false);
            }
        }

        // ─────────────────────────────────────────────
        // ÉTAPE B (fin) : Désactiver les contacts éligibles
        // Seuls les contacts dont TOUTES les entreprises sont annulées
        // voient leur IsActive__c passer à false
        // ─────────────────────────────────────────────
        List<Contact> contactsToUpdate = new List<Contact>();
        for (Id cId : contactAllCanceled.keySet()) {
            if (contactAllCanceled.get(cId) == true) {
                contactsToUpdate.add(new Contact(
                    Id = cId,
                    IsActive__c = false
                ));
            }
        }

        // Si aucun contact à désactiver -> pas d'appel API inutile
        if (contactsToUpdate.isEmpty()) return;

        update contactsToUpdate;

        // ─────────────────────────────────────────────
        // ÉTAPE C : Synchronisation API externe
        // On envoie uniquement les contacts dont le statut a changé
        // Le callout est asynchrone (@future) car interdit dans un trigger
        // ─────────────────────────────────────────────
        Set<Id> inactiveIds = new Map<Id, Contact>(contactsToUpdate).keySet();
        ContactSyncCallout.syncContacts(inactiveIds);
    }
}
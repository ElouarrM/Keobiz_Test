/**
 * @description Handler du trigger AccountTrigger.
 *              Orchestre la détection des annulations de mission
 *              et délègue le traitement métier à MissionService.
 *
 *              Ce handler suit le pattern "Trigger Handler" qui consiste
 *              à garder le trigger vide de toute logique et à centraliser
 *              l'orchestration dans une classe dédiée et testable.
 *
 * @author      Monir EL OUARROUDI
 * @date        2026-06-06
 *
 * Responsabilités :
 *   - Détecter les Accounts dont MissionStatus__c passe à "canceled"
 *   - Ignorer les Accounts déjà annulés ou non modifiés
 *   - Déléguer le traitement à MissionService
 *
 * Bonnes pratiques appliquées :
 *   - Aucune logique métier dans le trigger (pattern Trigger Handler)
 *   - Aucun SOQL dans les boucles (bulk-safe, 200 accounts)
 *   - Comparaison old/new pour éviter les déclenchements inutiles
 *   - Appel au service uniquement si la liste n'est pas vide
 */
public class AccountTriggerHandler {

    /**
     * @description Méthode principale appelée par AccountTrigger.
     *              Compare les anciennes et nouvelles valeurs de MissionStatus__c
     *              pour identifier uniquement les Accounts qui viennent
     *              de passer à "canceled" dans cette transaction.
     *
     * @param newAccounts  Liste des Accounts avec leurs nouvelles valeurs (Trigger.new)
     * @param oldMap       Map des Accounts avec leurs anciennes valeurs (Trigger.oldMap)
     */
    public static void handle(List<Account> newAccounts, Map<Id, Account> oldMap) {

        // ─────────────────────────────────────────────
        // Récupérer MissionStatus__c depuis l'org
        // Trigger.new ne contient pas forcément tous les champs custom
        // on recharge explicitement le champ pour être sûr d'avoir la valeur
        // ─────────────────────────────────────────────
        Set<Id> accountIds = new Map<Id, Account>(newAccounts).keySet();
        Map<Id, Account> accountsWithStatus = new Map<Id, Account>([
            SELECT Id, MissionStatus__c
            FROM Account
            WHERE Id IN :accountIds
        ]);

        // ─────────────────────────────────────────────
        // Détecter les Accounts qui viennent de passer à "canceled"
        // On compare old vs new pour éviter de retraiter un Account
        // déjà annulé qui serait modifié pour une autre raison
        // ─────────────────────────────────────────────
        List<Account> canceledAccounts = new List<Account>();

        for (Account acc : newAccounts) {
            Account oldAcc = oldMap.get(acc.Id);
            Account freshAcc = accountsWithStatus.get(acc.Id);

            // L'ancienne valeur était différente de "canceled"
            Boolean wasActive = oldAcc.MissionStatus__c != 'canceled';

            // La nouvelle valeur est "canceled"
            Boolean isNowCanceled = freshAcc.MissionStatus__c == 'canceled';

            // Uniquement si le statut VIENT DE changer -> on traite
            if (wasActive && isNowCanceled) {
                canceledAccounts.add(freshAcc);
            }
        }

        // ─────────────────────────────────────────────
        // Déléguer au service métier uniquement si nécessaire
        // Ce guard évite un appel inutile à MissionService
        // si aucun Account n'a été annulé dans cette transaction
        // ─────────────────────────────────────────────
        if (!canceledAccounts.isEmpty()) {
            MissionService.processCanceledAccounts(canceledAccounts);
        }
    }
}
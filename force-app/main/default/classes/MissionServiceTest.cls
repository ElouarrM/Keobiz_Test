/**
 * @description Classe de test pour MissionService.
 *              Vérifie la logique métier principale de l'exercice :
 *              mise à jour de la date d'annulation et désactivation
 *              des contacts dont toutes les entreprises sont annulées.
 *
 *              Ces tests couvrent les scénarios clés demandés dans l'énoncé,
 *              notamment la vérification de TOUTES les entreprises d'un contact
 *              avant de le désactiver.
 *
 * @author      Monir EL OUARROUDI
 * @date        2026-06-06
 *
 * Cas testés :
 *   1. Contact avec une seule entreprise annulée -> devient inactif
 *   2. Contact avec deux entreprises, une seule annulée -> reste actif
 *   3. Contact avec deux entreprises, les deux annulées -> devient inactif
 *   4. Bulk : 200 accounts annulés simultanément -> tous traités correctement
 *
 * Couverture : 100% -> MissionService
 */
@isTest
private class MissionServiceTest {

    // ─────────────────────────────────────────────
    // Cas 1 : contact avec UNE seule entreprise annulée
    // Scénario de base : le contact doit devenir inactif
    // et MissionCanceledDate__c doit être rempli
    // ─────────────────────────────────────────────
    @isTest
    static void testContactBecomesInactiveWhenSingleAccountCanceled() {

        // Créer un Account actif
        Account acc = new Account(
            Name = 'Entreprise Test',
            MissionStatus__c = 'active'
        );
        insert acc;

        // Créer un Contact actif lié à cet Account
        Contact con = new Contact(
            FirstName = 'Jean',
            LastName = 'Dupont',
            IsActive__c = true,
            AccountId = acc.Id
        );
        insert con;

        // Vérifier que la relation AccountContactRelation a bien été créée
        // AccountId sur le Contact crée automatiquement une ACR
        List<AccountContactRelation> acrs = [
            SELECT Id FROM AccountContactRelation
            WHERE AccountId = :acc.Id AND ContactId = :con.Id
        ];
        System.assertEquals(1, acrs.size(),
            'La relation ACR doit exister automatiquement');

        // Déclencher l'annulation de la mission
        Test.startTest();
        acc.MissionStatus__c = 'canceled';
        update acc;
        Test.stopTest();

        // MissionCanceledDate__c doit être la date du jour
        Account updatedAcc = [
            SELECT MissionCanceledDate__c
            FROM Account
            WHERE Id = :acc.Id
        ];
        System.assertEquals(Date.today(), updatedAcc.MissionCanceledDate__c,
            'MissionCanceledDate__c doit être la date du jour');

        // Le contact doit être devenu inactif
        // car son unique entreprise est annulée
        Contact updatedCon = [
            SELECT IsActive__c
            FROM Contact
            WHERE Id = :con.Id
        ];
        System.assertEquals(false, updatedCon.IsActive__c,
            'Le contact doit être inactif car son unique entreprise est annulée');
    }

    // ─────────────────────────────────────────────
    // Cas 2 : contact avec DEUX entreprises, une seule annulée
    // Cas le plus important de l'énoncé : le contact NE DOIT PAS
    // être désactivé tant qu'il reste une entreprise active
    // ─────────────────────────────────────────────
    @isTest
    static void testContactStaysActiveWhenOneAccountStillActive() {

        // Créer deux Accounts actifs
        Account acc1 = new Account(
            Name = 'Entreprise 1',
            MissionStatus__c = 'active'
        );
        Account acc2 = new Account(
            Name = 'Entreprise 2',
            MissionStatus__c = 'active'
        );
        insert new List<Account>{ acc1, acc2 };

        // Créer un Contact lié au premier Account
        Contact con = new Contact(
            FirstName = 'Marie',
            LastName = 'Martin',
            IsActive__c = true,
            AccountId = acc1.Id
        );
        insert con;

        // Lier manuellement le Contact au deuxième Account via ACR
        AccountContactRelation acr = new AccountContactRelation(
            AccountId = acc2.Id,
            ContactId = con.Id
        );
        insert acr;

        // Annuler seulement acc1, acc2 reste actif
        Test.startTest();
        acc1.MissionStatus__c = 'canceled';
        update acc1;
        Test.stopTest();

        // Le contact doit rester actif
        // car acc2 est encore en mission active
        Contact updatedCon = [
            SELECT IsActive__c
            FROM Contact
            WHERE Id = :con.Id
        ];
        System.assertEquals(true, updatedCon.IsActive__c,
            'Le contact doit rester actif car il a encore une entreprise active');
    }

    // ─────────────────────────────────────────────
    // Cas 3 : contact avec DEUX entreprises, les DEUX annulées
    // Toutes les entreprises étant annulées -> le contact doit
    // être désactivé même si l'annulation se fait en deux temps
    // ─────────────────────────────────────────────
    @isTest
    static void testContactBecomesInactiveWhenAllAccountsCanceled() {

        // Créer un Account actif et un Account déjà annulé
        Account acc1 = new Account(
            Name = 'Entreprise A',
            MissionStatus__c = 'active'
        );
        Account acc2 = new Account(
            Name = 'Entreprise B',
            MissionStatus__c = 'canceled'
        );
        insert new List<Account>{ acc1, acc2 };

        // Créer un Contact lié au premier Account
        Contact con = new Contact(
            FirstName = 'Pierre',
            LastName = 'Durand',
            IsActive__c = true,
            AccountId = acc1.Id
        );
        insert con;

        // Lier manuellement le Contact au deuxième Account via ACR
        AccountContactRelation acr = new AccountContactRelation(
            AccountId = acc2.Id,
            ContactId = con.Id
        );
        insert acr;

        // Annuler acc1 -> les deux entreprises sont maintenant annulées
        Test.startTest();
        acc1.MissionStatus__c = 'canceled';
        update acc1;
        Test.stopTest();

        // Le contact doit être désactivé
        // car toutes ses entreprises sont maintenant annulées
        Contact updatedCon = [
            SELECT IsActive__c
            FROM Contact
            WHERE Id = :con.Id
        ];
        System.assertEquals(false, updatedCon.IsActive__c,
            'Le contact doit être inactif car toutes ses entreprises sont annulées');
    }

    // ─────────────────────────────────────────────
    // Cas 4 : bulk : 200 accounts annulés simultanément
    // Valide que le trigger est bulk-safe comme exigé dans l'énoncé.
    // Aucun SOQL dans les boucles ne doit provoquer de LimitException.
    // ─────────────────────────────────────────────
    @isTest
    static void testBulk200Accounts() {

        // Créer 200 Accounts actifs, limite maximale d'un trigger batch
        List<Account> accounts = new List<Account>();
        for (Integer i = 0; i < 200; i++) {
            accounts.add(new Account(
                Name = 'Entreprise Bulk ' + i,
                MissionStatus__c = 'active'
            ));
        }
        insert accounts;

        // Annuler les 200 en une seule transaction
        Test.startTest();
        for (Account acc : accounts) {
            acc.MissionStatus__c = 'canceled';
        }
        update accounts;
        Test.stopTest();

        // Vérifier que chaque account a sa date d'annulation remplie
        List<Account> updatedAccounts = [
            SELECT MissionCanceledDate__c
            FROM Account
            WHERE Id IN :new Map<Id, Account>(accounts).keySet()
        ];

        for (Account acc : updatedAccounts) {
            System.assertEquals(Date.today(), acc.MissionCanceledDate__c,
                'Chaque account doit avoir MissionCanceledDate__c rempli');
        }
    }
}
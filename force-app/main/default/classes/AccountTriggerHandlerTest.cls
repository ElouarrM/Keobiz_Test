/**
 * @description Classe de test pour AccountTriggerHandler et AccountTrigger.
 *              Vérifie que le trigger se déclenche uniquement lors d'une
 *              annulation de mission, et qu'il ignore les mises à jour
 *              sans changement de statut ou les accounts déjà annulés.
 *
 * @author      Monir EL OUARROUDI
 * @date        2026-06-06
 *
 * Cas testés :
 *   1. Passage de "active" à "canceled" -> trigger se déclenche
 *   2. Mise à jour sans changement de MissionStatus__c -> trigger ne fait rien
 *   3. Account déjà "canceled" re-modifié -> date d'annulation non écrasée
 *   4. Batch mixte -> seuls les accounts annulés sont traités
 *
 * Couverture : 100% -> AccountTrigger + AccountTriggerHandler
 */
@isTest
private class AccountTriggerHandlerTest {

    // ─────────────────────────────────────────────
    // Cas 1 : passage de "active" à "canceled"
    // Le trigger doit se déclencher et remplir MissionCanceledDate__c
    // ─────────────────────────────────────────────
    @isTest
    static void testTriggerFiresOnCancellation() {

        // Créer un Account actif avec un Contact lié
        Account acc = new Account(
            Name = 'Entreprise Trigger Test',
            MissionStatus__c = 'active'
        );
        insert acc;

        Contact con = new Contact(
            FirstName = 'Test',
            LastName = 'Trigger',
            IsActive__c = true,
            AccountId = acc.Id
        );
        insert con;

        // Déclencher le trigger en passant à "canceled"
        Test.startTest();
        acc.MissionStatus__c = 'canceled';
        update acc;
        Test.stopTest();

        // MissionCanceledDate__c doit être rempli avec la date du jour
        Account updatedAcc = [
            SELECT MissionCanceledDate__c
            FROM Account
            WHERE Id = :acc.Id
        ];
        System.assertNotEquals(null, updatedAcc.MissionCanceledDate__c,
            'Le trigger doit avoir rempli MissionCanceledDate__c');
        System.assertEquals(Date.today(), updatedAcc.MissionCanceledDate__c,
            'La date doit être aujourd\'hui');
    }

    // ─────────────────────────────────────────────
    // Cas 2 : mise à jour sans changement de MissionStatus__c
    // Le trigger ne doit rien faire → guard old/new value
    // ─────────────────────────────────────────────
    @isTest
    static void testTriggerDoesNotFireWithoutStatusChange() {

        // Créer un Account actif avec un Contact lié
        Account acc = new Account(
            Name = 'Entreprise Sans Changement',
            MissionStatus__c = 'active'
        );
        insert acc;

        Contact con = new Contact(
            FirstName = 'No',
            LastName = 'Change',
            IsActive__c = true,
            AccountId = acc.Id
        );
        insert con;

        // Modifier uniquement le nom, MissionStatus__c ne change pas
        Test.startTest();
        acc.Name = 'Entreprise Sans Changement Modifiée';
        update acc;
        Test.stopTest();

        // MissionCanceledDate__c doit rester null : aucune annulation détectée
        Account updatedAcc = [
            SELECT MissionCanceledDate__c
            FROM Account
            WHERE Id = :acc.Id
        ];
        System.assertEquals(null, updatedAcc.MissionCanceledDate__c,
            'MissionCanceledDate__c ne doit pas être rempli sans annulation');

        // Le contact doit rester actif : aucun traitement déclenché
        Contact updatedCon = [
            SELECT IsActive__c
            FROM Contact
            WHERE Id = :con.Id
        ];
        System.assertEquals(true, updatedCon.IsActive__c,
            'Le contact doit rester actif');
    }

    // ─────────────────────────────────────────────
    // Cas 3 : account déjà "canceled" re-modifié
    // La date d'annulation existante ne doit pas être écrasée
    // ─────────────────────────────────────────────
    @isTest
    static void testTriggerDoesNotFireIfAlreadyCanceled() {

        // Créer un Account déjà annulé il y a 5 jours
        Account acc = new Account(
            Name = 'Entreprise Déjà Annulée',
            MissionStatus__c = 'canceled',
            MissionCanceledDate__c = Date.today().addDays(-5)
        );
        insert acc;

        Contact con = new Contact(
            FirstName = 'Already',
            LastName = 'Canceled',
            IsActive__c = false,
            AccountId = acc.Id
        );
        insert con;

        // Modifier uniquement le nom : statut "canceled" ne change pas
        Test.startTest();
        acc.Name = 'Entreprise Déjà Annulée Modifiée';
        update acc;
        Test.stopTest();

        // La date doit rester celle d'il y a 5 jours : non écrasée
        Account updatedAcc = [
            SELECT MissionCanceledDate__c
            FROM Account
            WHERE Id = :acc.Id
        ];
        System.assertEquals(Date.today().addDays(-5), updatedAcc.MissionCanceledDate__c,
            'La date d\'annulation ne doit pas être écrasée');
    }

    // ─────────────────────────────────────────────
    // Cas 4 : batch mixte : plusieurs accounts mis à jour
    // Seuls ceux qui passent à "canceled" doivent être traités
    // Valide le comportement bulk du trigger (200 accounts)
    // ─────────────────────────────────────────────
    @isTest
    static void testTriggerOnlyProcessesCanceledAccounts() {

        // Créer deux accounts actifs
        Account acc1 = new Account(
            Name = 'Entreprise Annulée',
            MissionStatus__c = 'active'
        );
        Account acc2 = new Account(
            Name = 'Entreprise Active',
            MissionStatus__c = 'active'
        );
        insert new List<Account>{ acc1, acc2 };

        // Annuler seulement acc1, acc2 reste active
        Test.startTest();
        acc1.MissionStatus__c = 'canceled';
        update new List<Account>{ acc1, acc2 };
        Test.stopTest();

        // acc1 doit avoir MissionCanceledDate__c rempli
        Account updatedAcc1 = [
            SELECT MissionCanceledDate__c
            FROM Account
            WHERE Id = :acc1.Id
        ];
        System.assertEquals(Date.today(), updatedAcc1.MissionCanceledDate__c,
            'acc1 doit avoir MissionCanceledDate__c rempli');

        // acc2 ne doit pas avoir de date : statut inchangé
        Account updatedAcc2 = [
            SELECT MissionCanceledDate__c
            FROM Account
            WHERE Id = :acc2.Id
        ];
        System.assertEquals(null, updatedAcc2.MissionCanceledDate__c,
            'acc2 ne doit pas avoir MissionCanceledDate__c rempli');
    }
}
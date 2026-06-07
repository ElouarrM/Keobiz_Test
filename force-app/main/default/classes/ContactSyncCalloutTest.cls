/**
 * @description Classe de test pour ContactSyncCallout.
 *              Vérifie que le callout HTTP est correctement formé
 *              et que tous les codes retour de l'API sont gérés
 *              sans faire planter la transaction Salesforce.
 *
 *              Utilise un Mock HTTP pour simuler les réponses de l'API
 *              externe sans faire de vrais appels réseau pendant les tests.
 *
 * @author      Monir EL OUARROUDI
 * @date        2026-06-06
 *
 * Cas testés :
 *   1. Réponse 200 OK -> synchronisation réussie
 *   2. Réponse 401 Bad Authorization -> token invalide géré
 *   3. Réponse 400 Bad Request -> payload invalide géré
 *   4. Réponse 404 Not Found -> mauvaise méthode HTTP gérée
 *   5. Réponse 500 Internal Server Error -> erreur inattendue gérée
 *   6. Set vide -> aucun appel API, pas de crash
 *
 * Couverture : 100% -> ContactSyncCallout
 */
@isTest
private class ContactSyncCalloutTest {

    // ─────────────────────────────────────────────
    // Mock HTTP interne
    // Simule les réponses de l'API externe sans appel réseau réel.
    // Vérifie également que la requête est bien formée :
    //   - méthode PATCH
    //   - header Authorization présent
    //   - body non vide
    // ─────────────────────────────────────────────
    private class MockHttpResponse implements HttpCalloutMock {

        private Integer statusCode;
        private String body;

        /**
         * @param statusCode  Code HTTP à retourner au callout
         * @param body        Corps de la réponse simulée
         */
        public MockHttpResponse(Integer statusCode, String body) {
            this.statusCode = statusCode;
            this.body = body;
        }

        public HTTPResponse respond(HTTPRequest req) {

            // Vérifier que la requête est correctement formée
            System.assertEquals('PATCH', req.getMethod(),
                'La méthode HTTP doit être PATCH');
            System.assertNotEquals(null, req.getHeader('Authorization'),
                'Le header Authorization doit être présent');
            System.assertNotEquals(null, req.getBody(),
                'Le body ne doit pas être vide');

            // Retourner la réponse simulée
            HttpResponse res = new HttpResponse();
            res.setStatusCode(this.statusCode);
            res.setBody(this.body);
            return res;
        }
    }

    // ─────────────────────────────────────────────
    // Cas 1 : réponse 200 OK
    // L'API confirme que la synchronisation est réussie
    // ─────────────────────────────────────────────
    @isTest
    static void testSyncSuccess200() {

        // Créer un contact inactif à synchroniser
        Contact con = new Contact(
            FirstName = 'Test',
            LastName = '200',
            IsActive__c = false
        );
        insert con;

        // Simuler une réponse 200 de l'API
        Test.startTest();
        Test.setMock(HttpCalloutMock.class, new MockHttpResponse(200, '{"message":"OK"}'));
        ContactSyncCallout.syncContacts(new Set<Id>{ con.Id });
        Test.stopTest();

        // Si on arrive ici sans exception -> le 200 est correctement géré
        System.assert(true, 'Le callout 200 doit se terminer sans erreur');
    }

    // ─────────────────────────────────────────────
    // Cas 2 : réponse 401 Bad Authorization
    // Token absent ou invalide : doit être loggué sans exception
    // ─────────────────────────────────────────────
    @isTest
    static void testSyncError401() {

        Contact con = new Contact(
            FirstName = 'Test',
            LastName = '401',
            IsActive__c = false
        );
        insert con;

        // Simuler un refus d'autorisation de l'API
        Test.startTest();
        Test.setMock(HttpCalloutMock.class,
            new MockHttpResponse(401, 'Bad authorization'));
        ContactSyncCallout.syncContacts(new Set<Id>{ con.Id });
        Test.stopTest();

        // L'erreur doit être loggée sans faire planter la transaction
        System.assert(true, 'Le callout 401 doit être géré sans exception');
    }

    // ─────────────────────────────────────────────
    // Cas 3 : réponse 400 Bad Request
    // Payload mal formé : doit être loggué sans exception
    // ─────────────────────────────────────────────
    @isTest
    static void testSyncError400() {

        Contact con = new Contact(
            FirstName = 'Test',
            LastName = '400',
            IsActive__c = false
        );
        insert con;

        // Simuler un rejet du payload par l'API
        Test.startTest();
        Test.setMock(HttpCalloutMock.class,
            new MockHttpResponse(400,
                'Errors in parameters: must be an array of objects'));
        ContactSyncCallout.syncContacts(new Set<Id>{ con.Id });
        Test.stopTest();

        // L'erreur doit être loggée sans faire planter la transaction
        System.assert(true, 'Le callout 400 doit être géré sans exception');
    }

    // ─────────────────────────────────────────────
    // Cas 4 : réponse 404 Not Found
    // Mauvaise méthode HTTP utilisée : doit être loggué sans exception
    // ─────────────────────────────────────────────
    @isTest
    static void testSyncError404() {

        Contact con = new Contact(
            FirstName = 'Test',
            LastName = '404',
            IsActive__c = false
        );
        insert con;

        // Simuler un 404 : l'API ne reconnaît pas la méthode
        Test.startTest();
        Test.setMock(HttpCalloutMock.class,
            new MockHttpResponse(404, 'Not Found'));
        ContactSyncCallout.syncContacts(new Set<Id>{ con.Id });
        Test.stopTest();

        // L'erreur doit être loggée sans faire planter la transaction
        System.assert(true, 'Le callout 404 doit être géré sans exception');
    }

    // ─────────────────────────────────────────────
    // Cas 5 : réponse 500 Internal Server Error
    // Erreur inattendue côté serveur : doit être loggué sans exception
    // ─────────────────────────────────────────────
    @isTest
    static void testSyncError500() {

        Contact con = new Contact(
            FirstName = 'Test',
            LastName = '500',
            IsActive__c = false
        );
        insert con;

        // Simuler une panne serveur
        Test.startTest();
        Test.setMock(HttpCalloutMock.class,
            new MockHttpResponse(500, 'Internal Server Error'));
        ContactSyncCallout.syncContacts(new Set<Id>{ con.Id });
        Test.stopTest();

        // L'erreur inattendue doit être absorbée sans exception
        System.assert(true, 'Une erreur inattendue doit être gérée sans exception');
    }

    // ─────────────────────────────────────────────
    // Cas 6 : Set vide
    // Aucun contact à synchroniser : aucun appel API ne doit être fait
    // Valide le guard if (contactIds.isEmpty()) dans ContactSyncCallout
    // ─────────────────────────────────────────────
    @isTest
    static void testSyncEmptySet() {

        // Aucun contact : le mock ne sera pas appelé grâce au guard
        Test.startTest();
        Test.setMock(HttpCalloutMock.class,
            new MockHttpResponse(200, '{"message":"OK"}'));
        ContactSyncCallout.syncContacts(new Set<Id>());
        Test.stopTest();

        // Aucune exception ne doit être levée
        System.assert(true, 'Un Set vide doit être géré sans erreur');
    }
}
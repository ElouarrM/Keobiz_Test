/**
 * @description Service responsable de la synchronisation des contacts
 *              avec le serveur externe via une API REST.
 *              Envoie en bulk le statut d'activité des contacts
 *              dont IsActive__c vient d'être mis à jour.
 *
 *              Utilise @future(callout=true) car les appels HTTP
 *              ne sont pas autorisés directement dans un trigger,
 *              ils doivent être exécutés de façon asynchrone.
 *
 * @author      Monir
 * @date        2026-06-06
 *
 * Dépendances :
 *   - Named Credential : Lambda_Sync_API (URL de l'API)
 *   - Custom Metadata  : API_Config__mdt.Lambda_Sync (token d'auth)
 *
 * Codes retour gérés :
 *   - 200 : synchronisation réussie
 *   - 400 : payload invalide
 *   - 401 : token d'autorisation manquant ou incorrect
 *   - 404 : mauvaise méthode HTTP utilisée
 *
 * Bonnes pratiques appliquées :
 *   - URL externalisée dans Named Credential (pas d'URL en dur)
 *   - Token externalisé dans Custom Metadata (pas de secret en dur)
 *   - Gestion explicite de chaque code retour API
 *   - Try/catch pour absorber les pannes réseau sans planter la transaction
 *   - Guard sur liste vide pour éviter un appel API inutile
 */
public class ContactSyncCallout {

    /**
     * @description Envoie une requête PATCH à l'API externe pour synchroniser
     *              le statut d'activité des contacts en bulk.
     *              Méthode asynchrone obligatoire car appelée depuis un trigger.
     *
     * @param contactIds  Set des IDs des contacts dont IsActive__c a changé
     */
    @future(callout=true)
    public static void syncContacts(Set<Id> contactIds) {

        // Guard : éviter un appel API inutile si le set est vide
        if (contactIds.isEmpty()) return;

        // ─────────────────────────────────────────────
        // Récupérer la configuration depuis Custom Metadata
        // Le token est stocké en Custom Metadata pour ne jamais
        // avoir de secret en dur dans le code source
        // ─────────────────────────────────────────────
        API_Config__mdt config = [
            SELECT Endpoint__c, Auth_Token__c
            FROM API_Config__mdt
            WHERE DeveloperName = 'Lambda_Sync'
            LIMIT 1
        ];

        // ─────────────────────────────────────────────
        // Récupérer les contacts avec leur statut actuel
        // On recharge depuis la base pour avoir les valeurs
        // après le DML update effectué dans MissionService
        // ─────────────────────────────────────────────
        List<Contact> contacts = [
            SELECT Id, IsActive__c
            FROM Contact
            WHERE Id IN :contactIds
        ];

        // ─────────────────────────────────────────────
        // Construire le payload JSON
        // Format attendu par l'API : [{id: string, is_active: boolean}]
        // ─────────────────────────────────────────────
        List<Map<String, Object>> payload = new List<Map<String, Object>>();
        for (Contact c : contacts) {
            Map<String, Object> item = new Map<String, Object>();
            item.put('id', c.Id);
            item.put('is_active', c.IsActive__c);
            payload.add(item);
        }

        String jsonBody = JSON.serialize(payload);

        // ─────────────────────────────────────────────
        // Construire la requête HTTP
        // L'URL est gérée via Named Credential (callout:Lambda_Sync_API)
        // ce qui évite de mettre l'URL en dur dans le code
        // et permet de la modifier sans redéployer
        // ─────────────────────────────────────────────
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:Lambda_Sync_API');
        req.setMethod('PATCH');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Authorization', config.Auth_Token__c);
        req.setBody(jsonBody);

        Http http = new Http();

        // ─────────────────────────────────────────────
        // Envoyer la requête et gérer chaque code retour
        // Le try/catch absorbe les pannes réseau pour ne pas
        // faire échouer toute la transaction Salesforce
        // ─────────────────────────────────────────────
        try {
            HttpResponse res = http.send(req);

            if (res.getStatusCode() == 200) {
                // Succès : synchronisation confirmée par le serveur
                System.debug('Sync OK : ' + res.getBody());

            } else if (res.getStatusCode() == 401) {
                // Token absent ou invalide : vérifier Custom Metadata
                System.debug('Erreur 401 : token d\'autorisation invalide ou manquant');

            } else if (res.getStatusCode() == 400) {
                // Payload mal formé : vérifier la structure JSON envoyée
                System.debug('Erreur 400 : payload invalide - ' + res.getBody());

            } else if (res.getStatusCode() == 404) {
                // Mauvaise méthode HTTP : l'API n'accepte que PATCH
                System.debug('Erreur 404 : méthode incorrecte, vérifier que la méthode est PATCH');

            } else {
                // Erreur inattendue : logguer pour investigation
                System.debug('Erreur inattendue : ' + res.getStatusCode() + ' - ' + res.getBody());
            }

        } catch (Exception e) {
            // Panne réseau ou timeout : on logge sans faire planter
            // la transaction Salesforce principale
            System.debug('Exception lors du callout : ' + e.getMessage());
        }
    }
}
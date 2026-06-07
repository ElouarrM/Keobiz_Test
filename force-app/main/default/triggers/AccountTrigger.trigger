/**
 * @description Trigger sur l'objet Account.
 *              Point d'entrée unique pour toutes les opérations
 *              après mise à jour d'un Account.
 *
 *              Suit le pattern "Trigger Handler" : ce trigger ne contient
 *              aucune logique métier. Toute l'orchestration est déléguée
 *              à AccountTriggerHandler pour garantir :
 *                - La testabilité du code
 *                - La lisibilité et la maintenabilité
 *                - Le respect du principe de responsabilité unique
 *
 * @author      Monir EL OUARROUDI
 * @date        2026-06-06
 *
 * Événements gérés :
 *   - after update : détection des annulations de mission
 *
 * Classe handler :
 *   - AccountTriggerHandler.handle(Trigger.new, Trigger.oldMap)
 */
trigger AccountTrigger on Account (after update) {
    AccountTriggerHandler.handle(Trigger.new, Trigger.oldMap);
}
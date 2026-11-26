/**
 * Agent action: lists the verified shopper's shipments for an order, with return eligibility per shipment.
 * Always filtered by the verified Contact, so another shopper's order is reported as not found.
 */
public without sharing class AR_GetOrderShipments {
    public class Request {
        @InvocableVariable(
            label='Order Number'
            description='Order number to look up, for example AR-10002. Leave blank to list all of the verified shopper\'s shipments.'
        )
        public String orderNumber;

        @InvocableVariable(
            label='Verified Contact Id'
            description='Contact Id of the verified shopper, taken from the agent variable set by Verify Shopper.'
            required=true
        )
        public String verifiedContactId;
    }

    public class Response {
        @InvocableVariable(label='Found' description='True when at least one shipment was found for the verified shopper.')
        public Boolean found;

        @InvocableVariable(label='Shipment Count' description='Number of shipments found.')
        public Decimal shipmentCount;

        @InvocableVariable(label='Eligible Count' description='Number of shipments that can be returned.')
        public Decimal eligibleCount;

        @InvocableVariable(label='Shipment Details' description='One line per shipment with item, status, delivery date, final-sale flag, return eligibility and reason.')
        public String shipmentDetails;

        @InvocableVariable(label='Message' description='Summary message for the agent.')
        public String message;
    }

    @InvocableMethod(
        label='Get Order Shipments'
        description='Returns every shipment on the verified shopper\'s order with status, delivery date and return eligibility with the reason.'
    )
    public static List<Response> getShipments(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request req : requests) {
            responses.add(handle(req));
        }
        return responses;
    }

    private static Response handle(Request req) {
        Response res = new Response();
        res.found = false;
        res.shipmentCount = 0;
        res.eligibleCount = 0;
        res.shipmentDetails = '';

        if (!AR_ReturnEligibility.isValidContactId(req.verifiedContactId)) {
            res.message = 'The shopper is not verified. Ask for the order number and email and run Verify Shopper first.';
            return res;
        }
        Id contactId = Id.valueOf(req.verifiedContactId.trim());
        String orderNumber = AR_VerifyShopper.normalizeOrderNumber(req.orderNumber);

        List<Shop_Order__c> shipments;
        if (orderNumber == null) {
            shipments = [
                SELECT Id, Name, Order_Number__c, Item__c, Status__c, Delivered_Date__c, Final_Sale__c
                FROM Shop_Order__c
                WHERE Contact__c = :contactId
                ORDER BY Order_Number__c, Name
                LIMIT 50
            ];
        } else {
            shipments = [
                SELECT Id, Name, Order_Number__c, Item__c, Status__c, Delivered_Date__c, Final_Sale__c
                FROM Shop_Order__c
                WHERE Contact__c = :contactId AND Order_Number__c = :orderNumber
                ORDER BY Name
            ];
        }

        if (shipments.isEmpty()) {
            res.message = orderNumber == null
                ? 'No shipments were found for the verified shopper.'
                : 'No order ' + orderNumber + ' was found for the verified shopper. Only orders that belong to the verified shopper can be shown.';
            return res;
        }

        Map<Id, AR_ReturnEligibility.Result> results = AR_ReturnEligibility.evaluate(shipments);
        Map<String, Integer> totalPerOrder = new Map<String, Integer>();
        for (Shop_Order__c s : shipments) {
            Integer n = totalPerOrder.get(s.Order_Number__c);
            totalPerOrder.put(s.Order_Number__c, n == null ? 1 : n + 1);
        }

        List<String> lines = new List<String>();
        Map<String, Integer> positionPerOrder = new Map<String, Integer>();
        Integer eligible = 0;
        for (Shop_Order__c s : shipments) {
            AR_ReturnEligibility.Result r = results.get(s.Id);
            Integer pos = positionPerOrder.containsKey(s.Order_Number__c) ? positionPerOrder.get(s.Order_Number__c) + 1 : 1;
            positionPerOrder.put(s.Order_Number__c, pos);
            if (r.isEligible) {
                eligible++;
            }
            lines.add(
                'Shipment ' + s.Name +
                ' (order ' + s.Order_Number__c + ', part ' + pos + ' of ' + totalPerOrder.get(s.Order_Number__c) + ')' +
                ' | Item: ' + s.Item__c +
                ' | Status: ' + s.Status__c +
                ' | Delivered: ' + (s.Delivered_Date__c == null ? 'not yet delivered' : s.Delivered_Date__c.format() + ' (' + r.daysSinceDelivery + ' days ago)') +
                ' | Final sale: ' + (s.Final_Sale__c ? 'Yes' : 'No') +
                ' | Returnable: ' + (r.isEligible ? 'YES' : 'NO') +
                ' | Reason: ' + r.reason
            );
        }

        res.found = true;
        res.shipmentCount = shipments.size();
        res.eligibleCount = eligible;
        res.shipmentDetails = String.join(lines, '\n');
        res.message = shipments.size() + ' shipment(s) found; ' + eligible + ' can be returned. Return window: ' + AR_ReturnEligibility.getReturnWindowDays() + ' days from delivery.';
        return res;
    }
}

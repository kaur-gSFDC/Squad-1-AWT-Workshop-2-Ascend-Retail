/**
 * Agent action: creates a return-request Case (Type = Return) for ONE eligible shipment.
 * Re-runs ownership and all eligibility checks before inserting, so the agent cannot be talked into an ineligible return.
 */
public without sharing class AR_CreateReturnRequest {
    public class Request {
        @InvocableVariable(
            label='Shipment Number'
            description='Shipment ID of the single shipment to return, exactly as listed by Get Order Shipments, for example SHP-0003.'
            required=true
        )
        public String shipmentNumber;

        @InvocableVariable(
            label='Verified Contact Id'
            description='Contact Id of the verified shopper, taken from the agent variable set by Verify Shopper.'
            required=true
        )
        public String verifiedContactId;

        @InvocableVariable(
            label='Return Reason'
            description='The shopper\'s reason for returning the item, in their own words.'
            required=true
        )
        public String returnReason;
    }

    public class Response {
        @InvocableVariable(label='Success' description='True when the return request Case was created.')
        public Boolean success;

        @InvocableVariable(label='Case Number' description='Case number of the new return request.')
        public String caseNumber;

        @InvocableVariable(label='Reason Code' description='ELIGIBLE, NOT_DELIVERED, FINAL_SALE, WINDOW_CLOSED, ALREADY_REQUESTED, NOT_FOUND or NOT_VERIFIED.')
        public String reasonCode;

        @InvocableVariable(label='Message' description='Result message to explain to the shopper.')
        public String message;
    }

    @InvocableMethod(
        label='Create Return Request'
        description='Creates a return request Case for one eligible shipment that belongs to the verified shopper. Re-checks all return rules first.'
    )
    public static List<Response> create(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request req : requests) {
            responses.add(handle(req));
        }
        return responses;
    }

    private static Response handle(Request req) {
        Response res = new Response();
        res.success = false;
        res.caseNumber = '';

        if (!AR_ReturnEligibility.isValidContactId(req.verifiedContactId)) {
            res.reasonCode = 'NOT_VERIFIED';
            res.message = 'The shopper is not verified, so no return request was created.';
            return res;
        }
        Id contactId = Id.valueOf(req.verifiedContactId.trim());
        String shipmentNumber = req.shipmentNumber == null ? '' : req.shipmentNumber.trim().toUpperCase();

        List<Shop_Order__c> shipments = [
            SELECT Id, Name, Order_Number__c, Item__c, Status__c, Delivered_Date__c, Final_Sale__c
            FROM Shop_Order__c
            WHERE Name = :shipmentNumber AND Contact__c = :contactId
            LIMIT 1
        ];
        if (shipments.isEmpty()) {
            res.reasonCode = 'NOT_FOUND';
            res.message = 'No shipment ' + shipmentNumber + ' was found for the verified shopper, so no return request was created.';
            return res;
        }

        Shop_Order__c shipment = shipments[0];
        AR_ReturnEligibility.Result r = AR_ReturnEligibility.evaluate(shipments).get(shipment.Id);
        res.reasonCode = r.reasonCode;
        if (!r.isEligible) {
            res.message = 'No return request was created for the ' + shipment.Item__c + ': ' + r.reason;
            return res;
        }

        Savepoint sp = Database.setSavepoint();
        try {
            Case c = new Case(
                Type = AR_ReturnEligibility.CASE_TYPE_RETURN,
                Origin = AR_ReturnEligibility.CASE_ORIGIN,
                Status = 'New',
                ContactId = contactId,
                AccountId = AR_ReturnEligibility.getAccountId(contactId),
                Shop_Order__c = shipment.Id,
                Subject = 'Return request: ' + shipment.Item__c + ' (' + shipment.Name + ', order ' + shipment.Order_Number__c + ')',
                Description = 'Return reason: ' + (String.isBlank(req.returnReason) ? 'Not provided' : req.returnReason.trim())
            );
            Id queueId = AR_ReturnEligibility.getSupportQueueId();
            if (queueId != null) {
                c.OwnerId = queueId;
            }
            insert c;

            shipment.Status__c = 'Return Requested';
            update shipment;

            res.success = true;
            res.caseNumber = [SELECT CaseNumber FROM Case WHERE Id = :c.Id].CaseNumber;
            res.message =
                'Return request ' + res.caseNumber + ' was created for the ' + shipment.Item__c +
                '. The returns team will email the next steps. Refunds are reviewed by the returns team after the item is received and inspected.';
        } catch (Exception e) {
            Database.rollback(sp);
            res.success = false;
            res.reasonCode = 'ERROR';
            res.message = 'The return request could not be created right now. Offer to connect the shopper with a person.';
        }
        return res;
    }
}

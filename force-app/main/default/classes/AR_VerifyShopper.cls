/**
 * Agent action: verifies a shopper by order number + the email on the order.
 * Failures always return the same generic message so the agent never reveals which value was wrong.
 */
public without sharing class AR_VerifyShopper {
    public static final String FAILED_MESSAGE = 'Those details could not be verified.';

    public class Request {
        @InvocableVariable(
            label='Order Number'
            description='The order number the shopper provided, for example AR-10001.'
            required=true
        )
        public String orderNumber;

        @InvocableVariable(
            label='Email'
            description='The email address the shopper says is on the order.'
            required=true
        )
        public String email;

        @InvocableVariable(
            label='Failed Attempts So Far'
            description='Number of failed verification attempts earlier in this conversation.'
        )
        public Decimal failedAttempts;
    }

    public class Response {
        @InvocableVariable(label='Is Verified' description='True only when the email matches the email on the order.')
        public Boolean isVerified;

        @InvocableVariable(label='Verified Contact Id' description='Internal Contact Id of the verified shopper. Never show it to the shopper.')
        public String verifiedContactId;

        @InvocableVariable(label='First Name' description='First name of the verified shopper, used for greeting.')
        public String firstName;

        @InvocableVariable(label='Verified Order Number' description='Normalized order number that was verified.')
        public String verifiedOrderNumber;

        @InvocableVariable(label='Failed Attempts' description='Total failed verification attempts in this conversation, including this one.')
        public Decimal failedAttempts;

        @InvocableVariable(label='Message' description='Result message to relay to the shopper.')
        public String message;
    }

    @InvocableMethod(
        label='Verify Shopper'
        description='Verifies an Ascend Retail shopper using the order number and the email address on the order.'
    )
    public static List<Response> verify(List<Request> requests) {
        Set<String> orderNumbers = new Set<String>();
        for (Request req : requests) {
            String num = normalizeOrderNumber(req.orderNumber);
            if (num != null) {
                orderNumbers.add(num);
            }
        }

        Map<String, Shop_Order__c> shipmentByOrder = new Map<String, Shop_Order__c>();
        for (Shop_Order__c s : [
            SELECT Order_Number__c, Contact__c, Contact__r.Email, Contact__r.FirstName
            FROM Shop_Order__c
            WHERE Order_Number__c IN :orderNumbers AND Contact__c != NULL
            ORDER BY Name
        ]) {
            String key = s.Order_Number__c.toUpperCase();
            if (!shipmentByOrder.containsKey(key)) {
                shipmentByOrder.put(key, s);
            }
        }

        List<Response> responses = new List<Response>();
        for (Request req : requests) {
            Response res = new Response();
            Decimal priorFailures = req.failedAttempts == null ? 0 : req.failedAttempts;
            String num = normalizeOrderNumber(req.orderNumber);
            String email = req.email == null ? null : req.email.trim().toLowerCase();
            Shop_Order__c match = num == null ? null : shipmentByOrder.get(num);

            if (match != null && String.isNotBlank(email) && match.Contact__r.Email != null &&
                match.Contact__r.Email.trim().toLowerCase() == email) {
                res.isVerified = true;
                res.verifiedContactId = match.Contact__c;
                res.firstName = match.Contact__r.FirstName;
                res.verifiedOrderNumber = num;
                res.failedAttempts = 0;
                res.message = 'Shopper verified.';
            } else {
                res.isVerified = false;
                res.verifiedContactId = '';
                res.firstName = '';
                res.verifiedOrderNumber = '';
                res.failedAttempts = priorFailures + 1;
                res.message = res.failedAttempts >= 3
                    ? FAILED_MESSAGE + ' The maximum number of attempts has been reached; offer to connect the shopper with a person.'
                    : FAILED_MESSAGE;
            }
            responses.add(res);
        }
        return responses;
    }

    public static String normalizeOrderNumber(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        return value.trim().toUpperCase();
    }
}

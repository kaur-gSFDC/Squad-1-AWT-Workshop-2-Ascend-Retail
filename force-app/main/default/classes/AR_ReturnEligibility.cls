/**
 * Ascend Retail return eligibility rules. Single source of truth used by both
 * Get Order Shipments (to explain) and Create Return Request (to re-check before insert).
 */
public without sharing class AR_ReturnEligibility {
    public static final String ELIGIBLE = 'ELIGIBLE';
    public static final String NOT_DELIVERED = 'NOT_DELIVERED';
    public static final String FINAL_SALE = 'FINAL_SALE';
    public static final String WINDOW_CLOSED = 'WINDOW_CLOSED';
    public static final String ALREADY_REQUESTED = 'ALREADY_REQUESTED';

    public static final String CASE_TYPE_RETURN = 'Return';
    public static final String CASE_ORIGIN = 'Agentforce';
    public static final String SUPPORT_QUEUE = 'Ascend_Retail_Support';

    private static final Integer DEFAULT_WINDOW_DAYS = 30;

    @TestVisible
    private static Integer windowDaysOverride;

    public class Result {
        public Shop_Order__c shipment;
        public Boolean isEligible = false;
        public String reasonCode;
        public String reason;
        public Integer daysSinceDelivery;
        public Integer daysLeft;
        public String existingCaseNumber;
    }

    public static Integer getReturnWindowDays() {
        if (windowDaysOverride != null) {
            return windowDaysOverride;
        }
        Return_Policy__mdt policy = Return_Policy__mdt.getInstance('Default');
        if (policy != null && policy.Return_Window_Days__c != null) {
            return policy.Return_Window_Days__c.intValue();
        }
        return DEFAULT_WINDOW_DAYS;
    }

    public static Map<Id, Result> evaluate(List<Shop_Order__c> shipments) {
        Integer windowDays = getReturnWindowDays();
        Date today = Date.today();

        Map<Id, String> existingReturnByShipment = new Map<Id, String>();
        for (Case c : [
            SELECT CaseNumber, Shop_Order__c
            FROM Case
            WHERE Type = :CASE_TYPE_RETURN AND Shop_Order__c IN :shipments
            ORDER BY CreatedDate
        ]) {
            if (!existingReturnByShipment.containsKey(c.Shop_Order__c)) {
                existingReturnByShipment.put(c.Shop_Order__c, c.CaseNumber);
            }
        }

        Map<Id, Result> results = new Map<Id, Result>();
        for (Shop_Order__c s : shipments) {
            Result r = new Result();
            r.shipment = s;
            Boolean delivered =
                (s.Status__c == 'Delivered' || s.Status__c == 'Return Requested') &&
                s.Delivered_Date__c != null;

            if (delivered) {
                r.daysSinceDelivery = s.Delivered_Date__c.daysBetween(today);
                r.daysLeft = windowDays - r.daysSinceDelivery;
            }

            if (!delivered) {
                r.reasonCode = NOT_DELIVERED;
                r.reason =
                    'It has not been delivered yet (current status: ' +
                    (s.Status__c == null ? 'Processing' : s.Status__c) +
                    '). Returns open once it is delivered.';
            } else if (s.Final_Sale__c) {
                r.reasonCode = FINAL_SALE;
                r.reason = 'It is a final-sale item, and final-sale items cannot be returned (see the Final-sale items policy).';
            } else if (r.daysSinceDelivery > windowDays) {
                r.reasonCode = WINDOW_CLOSED;
                r.reason =
                    'It was delivered ' +
                    r.daysSinceDelivery +
                    ' days ago, so the ' +
                    windowDays +
                    '-day return window has closed.';
            } else if (existingReturnByShipment.containsKey(s.Id) || s.Status__c == 'Return Requested') {
                r.reasonCode = ALREADY_REQUESTED;
                r.existingCaseNumber = existingReturnByShipment.get(s.Id);
                r.reason = r.existingCaseNumber != null
                    ? 'A return request (Case ' + r.existingCaseNumber + ') is already open for this item. Only one return request is allowed per shipment.'
                    : 'A return has already been requested for this item. Only one return request is allowed per shipment.';
            } else {
                r.isEligible = true;
                r.reasonCode = ELIGIBLE;
                r.reason =
                    'It was delivered ' +
                    r.daysSinceDelivery +
                    ' days ago and can be returned for another ' +
                    r.daysLeft +
                    (r.daysLeft == 1 ? ' day.' : ' days.');
                if (r.daysLeft == 0) {
                    r.reason = 'It was delivered ' + r.daysSinceDelivery + ' days ago. Today is the last day of the ' + windowDays + '-day return window, so it can still be returned today.';
                }
            }
            results.put(s.Id, r);
        }
        return results;
    }

    public static Id getSupportQueueId() {
        List<Group> queues = [
            SELECT Id
            FROM Group
            WHERE Type = 'Queue' AND DeveloperName = :SUPPORT_QUEUE
            LIMIT 1
        ];
        return queues.isEmpty() ? null : queues[0].Id;
    }

    public static Id getAccountId(Id contactId) {
        List<Contact> contacts = [SELECT AccountId FROM Contact WHERE Id = :contactId LIMIT 1];
        return contacts.isEmpty() ? null : contacts[0].AccountId;
    }

    public static Boolean isValidContactId(String value) {
        if (String.isBlank(value)) {
            return false;
        }
        try {
            return Id.valueOf(value.trim()).getSObjectType() == Contact.SObjectType;
        } catch (Exception e) {
            return false;
        }
    }
}

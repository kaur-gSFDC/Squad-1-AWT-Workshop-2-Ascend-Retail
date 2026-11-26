/**
 * Agent action (escalation fallback): creates an escalation Case with the conversation summary
 * and assigns it to the Ascend Retail Support queue, so the shopper never has to repeat themselves.
 */
public without sharing class AR_EscalateToHuman {
    public class Request {
        @InvocableVariable(
            label='Handoff Reason'
            description='Short reason for the handoff, for example Damaged item, Payment dispute, Shopper asked for a person, Failed verification, Refund demand, Question not covered by Knowledge.'
            required=true
        )
        public String reason;

        @InvocableVariable(
            label='Conversation Summary'
            description='Structured summary: shopper (and whether verified), order and item, what the shopper wants, what the agent already did, why it is handed off, suggested next step.'
            required=true
        )
        public String summary;

        @InvocableVariable(
            label='Verified Contact Id'
            description='Contact Id of the verified shopper from the agent variable. Leave blank if the shopper is not verified.'
        )
        public String verifiedContactId;

        @InvocableVariable(label='Order Number' description='Order number discussed, if any.')
        public String orderNumber;

        @InvocableVariable(
            label='Messaging Session Id'
            description='Id of the live chat session, if any, so the escalation Case is linked to the chat the support rep picks up.'
        )
        public String messagingSessionId;
    }

    public class Response {
        @InvocableVariable(label='Success' description='True when the escalation Case was created.')
        public Boolean success;

        @InvocableVariable(label='Case Number' description='Case number of the escalation Case to share with the shopper.')
        public String caseNumber;

        @InvocableVariable(label='Message' description='Result message for the shopper.')
        public String message;
    }

    @InvocableMethod(
        label='Escalate to Human'
        description='Hands the conversation to the Ascend Retail support team by creating an escalation Case with a summary.'
    )
    public static List<Response> escalate(List<Request> requests) {
        Id queueId = AR_ReturnEligibility.getSupportQueueId();
        List<Case> cases = new List<Case>();
        for (Request req : requests) {
            String reason = String.isBlank(req.reason) ? 'Customer handoff' : req.reason.trim();
            String orderNumber = AR_VerifyShopper.normalizeOrderNumber(req.orderNumber);
            Case c = new Case(
                Type = 'Escalation',
                Origin = AR_ReturnEligibility.CASE_ORIGIN,
                Status = 'New',
                Priority = 'High',
                Subject = ('Agent handoff: ' + reason + (orderNumber == null ? '' : ' (order ' + orderNumber + ')')).left(255),
                Description = req.summary
            );
            if (AR_ReturnEligibility.isValidContactId(req.verifiedContactId)) {
                c.ContactId = Id.valueOf(req.verifiedContactId.trim());
                c.AccountId = AR_ReturnEligibility.getAccountId(c.ContactId);
            }
            if (queueId != null) {
                c.OwnerId = queueId;
            }
            cases.add(c);
        }

        List<Response> responses = new List<Response>();
        try {
            insert cases;
            linkMessagingSessions(requests, cases);
            Map<Id, Case> byId = new Map<Id, Case>([SELECT CaseNumber FROM Case WHERE Id IN :cases]);
            for (Case c : cases) {
                Response res = new Response();
                res.success = true;
                res.caseNumber = byId.get(c.Id).CaseNumber;
                res.message = 'Handed off to the Ascend Retail support team with a summary. Reference: Case ' + res.caseNumber + '.';
                responses.add(res);
            }
        } catch (Exception e) {
            for (Request req : requests) {
                Response res = new Response();
                res.success = false;
                res.caseNumber = '';
                res.message = 'The handoff could not be logged automatically. Ask the shopper to contact Ascend Retail support directly.';
                responses.add(res);
            }
        }
        return responses;
    }

    // A failed link must never block the escalation Case itself.
    private static void linkMessagingSessions(List<Request> requests, List<Case> cases) {
        List<MessagingSession> sessions = new List<MessagingSession>();
        try {
            for (Integer i = 0; i < requests.size(); i++) {
                String sessionId = requests[i].messagingSessionId;
                if (String.isNotBlank(sessionId) && sessionId.trim().startsWith('0Mw')) {
                    sessions.add(new MessagingSession(Id = Id.valueOf(sessionId.trim()), CaseId = cases[i].Id));
                }
            }
            if (!sessions.isEmpty()) {
                Database.update(sessions, false);
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'ASCEND could not link messaging session: ' + e.getMessage());
        }
    }
}

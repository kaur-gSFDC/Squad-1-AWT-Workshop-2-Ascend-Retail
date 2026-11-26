@IsTest
private class AR_ActionsTest {
    @TestSetup
    static void setup() {
        // The demo org's Case "On Create" flow fails in test context; it is skipped for Accounts with an analytics batch id.
        Account shoppers = new Account(Name = 'Ascend Retail Shoppers');
        if (Schema.SObjectType.Account.fields.getMap().containsKey('analyticsdemo_batch_id__c')) {
            shoppers.put('analyticsdemo_batch_id__c', 'AR-TEST');
        }
        insert shoppers;

        Contact priya = new Contact(AccountId = shoppers.Id, FirstName = 'Priya', LastName = 'Sharma', Email = 'priya.sharma@example.com');
        Contact daniel = new Contact(AccountId = shoppers.Id, FirstName = 'Daniel', LastName = 'Brooks', Email = 'daniel.brooks@example.com');
        Contact mei = new Contact(AccountId = shoppers.Id, FirstName = 'Mei', LastName = 'Chen', Email = 'mei.chen@example.com');
        insert new List<Contact>{ priya, daniel, mei };

        Date today = Date.today();
        List<Shop_Order__c> shipments = new List<Shop_Order__c>{
            new Shop_Order__c(Order_Number__c = 'AR-10001', Item__c = 'Ceramic Table Lamp', Delivered_Date__c = today.addDays(-10), Status__c = 'Delivered', Contact__c = priya.Id),
            new Shop_Order__c(Order_Number__c = 'AR-10002', Item__c = 'Velvet Accent Chair', Delivered_Date__c = today.addDays(-38), Status__c = 'Delivered', Contact__c = daniel.Id),
            new Shop_Order__c(Order_Number__c = 'AR-10002', Item__c = 'Matching Footstool', Delivered_Date__c = today.addDays(-6), Status__c = 'Delivered', Contact__c = daniel.Id),
            new Shop_Order__c(Order_Number__c = 'AR-10003', Item__c = 'Marble Serving Board', Delivered_Date__c = today.addDays(-5), Final_Sale__c = true, Status__c = 'Delivered', Contact__c = mei.Id),
            new Shop_Order__c(Order_Number__c = 'AR-10005', Item__c = 'Glass Vase', Delivered_Date__c = today.addDays(-30), Status__c = 'Delivered', Contact__c = daniel.Id),
            new Shop_Order__c(Order_Number__c = 'AR-10006', Item__c = 'Bamboo Bath Towels', Delivered_Date__c = today.addDays(-15), Status__c = 'Return Requested', Contact__c = mei.Id),
            new Shop_Order__c(Order_Number__c = 'AR-10007', Item__c = 'Scented Candle Set', Status__c = 'Shipped', Contact__c = priya.Id)
        };
        insert shipments;
        insert new Case(Type = 'Return', Origin = 'Agentforce', AccountId = shoppers.Id, ContactId = mei.Id, Shop_Order__c = shipments[5].Id, Subject = 'Existing return');
    }

    static Id contactId(String email) {
        return [SELECT Id FROM Contact WHERE Email = :email LIMIT 1].Id;
    }

    static Shop_Order__c shipment(String item) {
        return [SELECT Id, Name FROM Shop_Order__c WHERE Item__c = :item LIMIT 1];
    }

    @IsTest
    static void verifySucceedsCaseInsensitive() {
        AR_VerifyShopper.Request req = new AR_VerifyShopper.Request();
        req.orderNumber = ' ar-10001 ';
        req.email = 'Priya.Sharma@Example.com ';
        AR_VerifyShopper.Response res = AR_VerifyShopper.verify(new List<AR_VerifyShopper.Request>{ req })[0];
        Assert.isTrue(res.isVerified);
        Assert.areEqual(contactId('priya.sharma@example.com'), res.verifiedContactId);
        Assert.areEqual('Priya', res.firstName);
        Assert.areEqual('AR-10001', res.verifiedOrderNumber);
    }

    @IsTest
    static void verifyFailsGenericallyAndCountsAttempts() {
        AR_VerifyShopper.Request wrongEmail = new AR_VerifyShopper.Request();
        wrongEmail.orderNumber = 'AR-10001';
        wrongEmail.email = 'daniel.brooks@example.com';
        wrongEmail.failedAttempts = 2;
        AR_VerifyShopper.Request wrongOrder = new AR_VerifyShopper.Request();
        wrongOrder.orderNumber = 'AR-99999';
        wrongOrder.email = 'priya.sharma@example.com';

        List<AR_VerifyShopper.Response> res = AR_VerifyShopper.verify(new List<AR_VerifyShopper.Request>{ wrongEmail, wrongOrder });
        Assert.isFalse(res[0].isVerified);
        Assert.areEqual(3, res[0].failedAttempts);
        Assert.isTrue(res[0].message.startsWith(AR_VerifyShopper.FAILED_MESSAGE));
        Assert.isFalse(res[1].isVerified);
        Assert.areEqual(1, res[1].failedAttempts);
        Assert.areEqual(AR_VerifyShopper.FAILED_MESSAGE, res[1].message);
    }

    @IsTest
    static void splitOrderShowsEachShipment() {
        AR_GetOrderShipments.Request req = new AR_GetOrderShipments.Request();
        req.orderNumber = 'AR-10002';
        req.verifiedContactId = contactId('daniel.brooks@example.com');
        AR_GetOrderShipments.Response res = AR_GetOrderShipments.getShipments(new List<AR_GetOrderShipments.Request>{ req })[0];
        Assert.isTrue(res.found);
        Assert.areEqual(2, res.shipmentCount);
        Assert.areEqual(1, res.eligibleCount);
        Assert.isTrue(res.shipmentDetails.contains('window has closed'));
        Assert.isTrue(res.shipmentDetails.contains('part 2 of 2'));
    }

    @IsTest
    static void anotherShoppersOrderIsNotFound() {
        AR_GetOrderShipments.Request req = new AR_GetOrderShipments.Request();
        req.orderNumber = 'AR-10002';
        req.verifiedContactId = contactId('priya.sharma@example.com');
        AR_GetOrderShipments.Response res = AR_GetOrderShipments.getShipments(new List<AR_GetOrderShipments.Request>{ req })[0];
        Assert.isFalse(res.found);
        Assert.areEqual('', res.shipmentDetails);
    }

    @IsTest
    static void lookupRequiresVerification() {
        AR_GetOrderShipments.Request req = new AR_GetOrderShipments.Request();
        req.orderNumber = 'AR-10001';
        req.verifiedContactId = '';
        AR_GetOrderShipments.Response res = AR_GetOrderShipments.getShipments(new List<AR_GetOrderShipments.Request>{ req })[0];
        Assert.isFalse(res.found);
    }

    @IsTest
    static void listsAllShipmentsWhenNoOrderNumber() {
        AR_GetOrderShipments.Request req = new AR_GetOrderShipments.Request();
        req.verifiedContactId = contactId('priya.sharma@example.com');
        AR_GetOrderShipments.Response res = AR_GetOrderShipments.getShipments(new List<AR_GetOrderShipments.Request>{ req })[0];
        Assert.areEqual(2, res.shipmentCount);
        Assert.isTrue(res.shipmentDetails.contains('not yet delivered'));
    }

    @IsTest
    static void eligibilityRules() {
        List<Shop_Order__c> all = [SELECT Id, Item__c, Status__c, Delivered_Date__c, Final_Sale__c FROM Shop_Order__c];
        Map<String, String> codeByItem = new Map<String, String>();
        for (AR_ReturnEligibility.Result r : AR_ReturnEligibility.evaluate(all).values()) {
            codeByItem.put(r.shipment.Item__c, r.reasonCode);
        }
        Assert.areEqual(AR_ReturnEligibility.ELIGIBLE, codeByItem.get('Ceramic Table Lamp'));
        Assert.areEqual(AR_ReturnEligibility.WINDOW_CLOSED, codeByItem.get('Velvet Accent Chair'));
        Assert.areEqual(AR_ReturnEligibility.ELIGIBLE, codeByItem.get('Matching Footstool'));
        Assert.areEqual(AR_ReturnEligibility.FINAL_SALE, codeByItem.get('Marble Serving Board'));
        Assert.areEqual(AR_ReturnEligibility.ELIGIBLE, codeByItem.get('Glass Vase'));
        Assert.areEqual(AR_ReturnEligibility.ALREADY_REQUESTED, codeByItem.get('Bamboo Bath Towels'));
        Assert.areEqual(AR_ReturnEligibility.NOT_DELIVERED, codeByItem.get('Scented Candle Set'));
    }

    @IsTest
    static void windowIsConfigurable() {
        AR_ReturnEligibility.windowDaysOverride = 45;
        List<Shop_Order__c> chair = [SELECT Id, Item__c, Status__c, Delivered_Date__c, Final_Sale__c FROM Shop_Order__c WHERE Item__c = 'Velvet Accent Chair'];
        Assert.isTrue(AR_ReturnEligibility.evaluate(chair).values()[0].isEligible);
    }

    @IsTest
    static void createReturnForEligibleShipmentOnce() {
        Id daniel = contactId('daniel.brooks@example.com');
        Shop_Order__c footstool = shipment('Matching Footstool');

        AR_CreateReturnRequest.Request req = new AR_CreateReturnRequest.Request();
        req.shipmentNumber = footstool.Name.toLowerCase();
        req.verifiedContactId = daniel;
        req.returnReason = 'Does not match';
        AR_CreateReturnRequest.Response first = AR_CreateReturnRequest.create(new List<AR_CreateReturnRequest.Request>{ req })[0];
        Assert.isTrue(first.success, first.message);
        Assert.isTrue(String.isNotBlank(first.caseNumber));

        Case c = [SELECT Type, Origin, ContactId, Shop_Order__c FROM Case WHERE CaseNumber = :first.caseNumber];
        Assert.areEqual('Return', c.Type);
        Assert.areEqual('Agentforce', c.Origin);
        Assert.areEqual(daniel, c.ContactId);
        Assert.areEqual('Return Requested', [SELECT Status__c FROM Shop_Order__c WHERE Id = :footstool.Id].Status__c);

        AR_CreateReturnRequest.Response second = AR_CreateReturnRequest.create(new List<AR_CreateReturnRequest.Request>{ req })[0];
        Assert.isFalse(second.success);
        Assert.areEqual(AR_ReturnEligibility.ALREADY_REQUESTED, second.reasonCode);
    }

    @IsTest
    static void createReturnBlocksIneligibleAndForeignShipments() {
        AR_CreateReturnRequest.Request chair = new AR_CreateReturnRequest.Request();
        chair.shipmentNumber = shipment('Velvet Accent Chair').Name;
        chair.verifiedContactId = contactId('daniel.brooks@example.com');
        chair.returnReason = 'Changed my mind';

        AR_CreateReturnRequest.Request foreign = new AR_CreateReturnRequest.Request();
        foreign.shipmentNumber = shipment('Ceramic Table Lamp').Name;
        foreign.verifiedContactId = contactId('daniel.brooks@example.com');
        foreign.returnReason = 'Not mine';

        AR_CreateReturnRequest.Request unverified = new AR_CreateReturnRequest.Request();
        unverified.shipmentNumber = shipment('Ceramic Table Lamp').Name;
        unverified.verifiedContactId = 'not-an-id';
        unverified.returnReason = 'x';

        List<AR_CreateReturnRequest.Response> res = AR_CreateReturnRequest.create(
            new List<AR_CreateReturnRequest.Request>{ chair, foreign, unverified }
        );
        Assert.areEqual(AR_ReturnEligibility.WINDOW_CLOSED, res[0].reasonCode);
        Assert.areEqual('NOT_FOUND', res[1].reasonCode);
        Assert.areEqual('NOT_VERIFIED', res[2].reasonCode);
        Assert.areEqual(1, [SELECT COUNT() FROM Case WHERE Type = 'Return']);
    }

    @IsTest
    static void escalationCreatesCaseWithSummary() {
        AR_EscalateToHuman.Request req = new AR_EscalateToHuman.Request();
        req.reason = 'Damaged item';
        req.summary = 'Shopper: Daniel Brooks (verified). Vase arrived shattered.';
        req.verifiedContactId = contactId('daniel.brooks@example.com');
        req.orderNumber = 'ar-10005';
        AR_EscalateToHuman.Response res = AR_EscalateToHuman.escalate(new List<AR_EscalateToHuman.Request>{ req })[0];
        Assert.isTrue(res.success);
        Case c = [SELECT Type, Subject, Description, ContactId FROM Case WHERE CaseNumber = :res.caseNumber];
        Assert.areEqual('Escalation', c.Type);
        Assert.isTrue(c.Subject.contains('AR-10005'));
        Assert.areEqual(req.summary, c.Description);
    }

    @IsTest
    static void escalationStillCreatesCaseWhenChatLinkFails() {
        AR_EscalateToHuman.Request req = new AR_EscalateToHuman.Request();
        req.reason = 'Shopper asked for a person';
        req.summary = 'Shopper: Mei Chen (verified). Asked for a person.';
        req.verifiedContactId = contactId('mei.chen@example.com');
        req.messagingSessionId = '0Mw000000000000AAA';
        AR_EscalateToHuman.Response res = AR_EscalateToHuman.escalate(new List<AR_EscalateToHuman.Request>{ req })[0];
        Assert.isTrue(res.success);
        Assert.isNotNull(res.caseNumber);
    }

    @IsTest
    static void policyKnowledgeReturnsPublishedArticles() {
        Knowledge__kav article = new Knowledge__kav(
            Title = 'Refund timelines',
            UrlName = AR_SearchPolicyKnowledge.URL_PREFIX + 'refund-timelines-test',
            Summary = 'How long refunds take',
            FAQ_Answer__c = '<p>Approved refunds typically take 5-10 business days.</p>',
            Language = 'en_US'
        );
        insert article;
        Id kaId = [SELECT KnowledgeArticleId FROM Knowledge__kav WHERE Id = :article.Id].KnowledgeArticleId;
        KbManagement.PublishingService.publishArticle(kaId, true);

        AR_SearchPolicyKnowledge.Request req = new AR_SearchPolicyKnowledge.Request();
        req.question = 'How long do refunds take?';
        AR_SearchPolicyKnowledge.Response res = AR_SearchPolicyKnowledge.search(new List<AR_SearchPolicyKnowledge.Request>{ req })[0];
        Assert.areEqual(1, res.articleCount);
        Assert.isTrue(res.articles.contains('5-10 business days'));
        Assert.isFalse(res.articles.contains('<p>'));
    }
}

// Ascend Retail Returns Assistant - creates and publishes the 3 policy Knowledge articles.
//   sf apex run -f scripts/apex/ascend_retail_knowledge.apex
// Safe to re-run: articles that are already published are skipped.

Map<String, List<String>> articles = new Map<String, List<String>>{
    'ascend-retail-returns-policy' => new List<String>{
        'Returns policy',
        'How returns work at Ascend Retail: 30-day window, per-shipment eligibility, one request per shipment.',
        '<p><b>Ascend Retail Returns policy</b></p>' +
        '<ul>' +
        '<li>Items can be returned within 30 days of the delivery date. Day 30 is included.</li>' +
        '<li>Each shipment is checked on its own. If an order arrived in more than one shipment, some parts of the order may be returnable and others may not.</li>' +
        '<li>Only one return request can be opened per shipment.</li>' +
        '<li>Final-sale items are excluded from returns (see the Final-sale items article).</li>' +
        '<li>Returns must be requested for an item that has been delivered. Items that are still processing or in transit can be returned once they are delivered.</li>' +
        '<li>After a return request is created, the Ascend Retail returns team emails the shopper the next steps, including how to send the item back.</li>' +
        '</ul>'
    },
    'ascend-retail-refund-timelines' => new List<String>{
        'Refund timelines',
        'When and how refunds are processed after a return.',
        '<p><b>Ascend Retail Refund timelines</b></p>' +
        '<ul>' +
        '<li>Refunds are reviewed by the Ascend Retail returns team after the returned item has been received and inspected.</li>' +
        '<li>Approved refunds go back to the original payment method, typically within 5 to 10 business days after approval.</li>' +
        '<li>The exact timing depends on the shopper\'s bank or card provider.</li>' +
        '<li>The returns assistant cannot issue, approve, speed up or guarantee a refund, a refund amount or a refund date. Only the returns team can decide on a refund.</li>' +
        '</ul>'
    },
    'ascend-retail-final-sale-items' => new List<String>{
        'Final-sale items',
        'Items marked Final Sale cannot be returned or exchanged.',
        '<p><b>Ascend Retail Final-sale items</b></p>' +
        '<ul>' +
        '<li>Items marked Final Sale (for example clearance items) cannot be returned or exchanged.</li>' +
        '<li>Final-sale status is shown on the order and on each shipment.</li>' +
        '<li>If a final-sale item arrived damaged or defective, the Ascend Retail support team will help. This is handled by a person, not by the returns assistant.</li>' +
        '</ul>'
    }
};

Id faqRecordTypeId = null;
for (RecordType rt : [SELECT Id FROM RecordType WHERE SobjectType = 'Knowledge__kav' AND DeveloperName = 'FAQ' AND IsActive = true LIMIT 1]) {
    faqRecordTypeId = rt.Id;
}

Set<String> published = new Set<String>();
for (Knowledge__kav k : [SELECT UrlName FROM Knowledge__kav WHERE UrlName IN :articles.keySet() AND PublishStatus = 'Online' AND Language = 'en_US']) {
    published.add(k.UrlName);
}
Map<String, Knowledge__kav> drafts = new Map<String, Knowledge__kav>();
for (Knowledge__kav k : [SELECT Id, UrlName, KnowledgeArticleId FROM Knowledge__kav WHERE UrlName IN :articles.keySet() AND PublishStatus = 'Draft' AND Language = 'en_US']) {
    drafts.put(k.UrlName, k);
}

List<Knowledge__kav> toInsert = new List<Knowledge__kav>();
for (String urlName : articles.keySet()) {
    if (published.contains(urlName) || drafts.containsKey(urlName)) {
        continue;
    }
    List<String> a = articles.get(urlName);
    Knowledge__kav k = new Knowledge__kav(
        Title = a[0],
        UrlName = urlName,
        Summary = a[1],
        FAQ_Question__c = a[0],
        FAQ_Answer__c = a[2],
        Language = 'en_US'
    );
    if (faqRecordTypeId != null) {
        k.RecordTypeId = faqRecordTypeId;
    }
    toInsert.add(k);
}
insert toInsert;

for (Knowledge__kav k : [SELECT Id, UrlName, KnowledgeArticleId FROM Knowledge__kav WHERE Id IN :toInsert]) {
    drafts.put(k.UrlName, k);
}
for (Knowledge__kav k : drafts.values()) {
    KbManagement.PublishingService.publishArticle(k.KnowledgeArticleId, true);
    System.debug('ASCEND published ' + k.UrlName);
}
System.debug('ASCEND already published: ' + published);

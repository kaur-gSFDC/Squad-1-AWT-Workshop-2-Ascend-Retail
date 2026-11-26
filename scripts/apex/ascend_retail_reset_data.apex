// Ascend Retail Returns Assistant - sample data reset (Squad 1, V1 Retail).
// Re-dates every shipment relative to TODAY. Run before CP2, the peer test and demo day:
//   sf apex run -f scripts/apex/ascend_retail_reset_data.apex
// Safe to re-run: removes previous sample shipments and their Cases, then recreates them.

Date today = Date.today();

Map<String, List<String>> shoppers = new Map<String, List<String>>{
    'priya.sharma@example.com' => new List<String>{ 'Priya', 'Sharma' },
    'daniel.brooks@example.com' => new List<String>{ 'Daniel', 'Brooks' },
    'mei.chen@example.com' => new List<String>{ 'Mei', 'Chen' },
    'carlos.rivera@example.com' => new List<String>{ 'Carlos', 'Rivera' }
};

List<Account> accounts = [SELECT Id FROM Account WHERE Name = 'Ascend Retail Shoppers' LIMIT 1];
Account acct = accounts.isEmpty() ? new Account(Name = 'Ascend Retail Shoppers') : accounts[0];
upsert acct;

Map<String, Contact> contactByEmail = new Map<String, Contact>();
for (Contact c : [SELECT Id, Email FROM Contact WHERE Email IN :shoppers.keySet()]) {
    contactByEmail.put(c.Email.toLowerCase(), c);
}
for (String email : shoppers.keySet()) {
    Contact c = contactByEmail.containsKey(email) ? contactByEmail.get(email) : new Contact(Email = email);
    c.FirstName = shoppers.get(email)[0];
    c.LastName = shoppers.get(email)[1];
    c.AccountId = acct.Id;
    contactByEmail.put(email, c);
}
upsert contactByEmail.values();

Set<Id> contactIds = new Set<Id>();
for (Contact c : contactByEmail.values()) {
    contactIds.add(c.Id);
}
List<Shop_Order__c> oldShipments = [SELECT Id FROM Shop_Order__c WHERE Contact__c IN :contactIds OR Order_Number__c LIKE 'AR-1000%'];
delete [SELECT Id FROM Case WHERE Shop_Order__c IN :oldShipments OR (ContactId IN :contactIds AND Origin = 'Agentforce')];
delete oldShipments;

Id priya = contactByEmail.get('priya.sharma@example.com').Id;
Id daniel = contactByEmail.get('daniel.brooks@example.com').Id;
Id mei = contactByEmail.get('mei.chen@example.com').Id;
Id carlos = contactByEmail.get('carlos.rivera@example.com').Id;

List<Shop_Order__c> shipments = new List<Shop_Order__c>{
    new Shop_Order__c(Order_Number__c = 'AR-10001', Item__c = 'Ceramic Table Lamp',   Delivered_Date__c = today.addDays(-10), Final_Sale__c = false, Status__c = 'Delivered',        Contact__c = priya),
    new Shop_Order__c(Order_Number__c = 'AR-10002', Item__c = 'Velvet Accent Chair',  Delivered_Date__c = today.addDays(-38), Final_Sale__c = false, Status__c = 'Delivered',        Contact__c = daniel),
    new Shop_Order__c(Order_Number__c = 'AR-10002', Item__c = 'Matching Footstool',   Delivered_Date__c = today.addDays(-6),  Final_Sale__c = false, Status__c = 'Delivered',        Contact__c = daniel),
    new Shop_Order__c(Order_Number__c = 'AR-10003', Item__c = 'Marble Serving Board', Delivered_Date__c = today.addDays(-5),  Final_Sale__c = true,  Status__c = 'Delivered',        Contact__c = mei),
    new Shop_Order__c(Order_Number__c = 'AR-10004', Item__c = 'Wool Area Rug',        Delivered_Date__c = today.addDays(-45), Final_Sale__c = false, Status__c = 'Delivered',        Contact__c = carlos),
    new Shop_Order__c(Order_Number__c = 'AR-10005', Item__c = 'Glass Vase',           Delivered_Date__c = today.addDays(-30), Final_Sale__c = false, Status__c = 'Delivered',        Contact__c = carlos),
    new Shop_Order__c(Order_Number__c = 'AR-10006', Item__c = 'Bamboo Bath Towels',   Delivered_Date__c = today.addDays(-15), Final_Sale__c = false, Status__c = 'Return Requested', Contact__c = mei),
    new Shop_Order__c(Order_Number__c = 'AR-10007', Item__c = 'Scented Candle Set',   Delivered_Date__c = null,               Final_Sale__c = false, Status__c = 'Shipped',          Contact__c = priya),
    new Shop_Order__c(Order_Number__c = 'AR-10008', Item__c = 'Linen Cushion Covers', Delivered_Date__c = today.addDays(-4),  Final_Sale__c = false, Status__c = 'Delivered',        Contact__c = priya),
    new Shop_Order__c(Order_Number__c = 'AR-10008', Item__c = 'Woven Storage Basket', Delivered_Date__c = today.addDays(-8),  Final_Sale__c = false, Status__c = 'Delivered',        Contact__c = priya)
};
insert shipments;

Shop_Order__c towels = [SELECT Id, Name FROM Shop_Order__c WHERE Id = :shipments[6].Id];
List<Group> queue = [SELECT Id FROM Group WHERE Type = 'Queue' AND DeveloperName = 'Ascend_Retail_Support' LIMIT 1];
Case existingReturn = new Case(
    Type = 'Return',
    Origin = 'Agentforce',
    Status = 'New',
    AccountId = acct.Id,
    ContactId = mei,
    Shop_Order__c = towels.Id,
    Subject = 'Return request: Bamboo Bath Towels (' + towels.Name + ', order AR-10006)',
    Description = 'Return reason: Colour not as pictured'
);
if (!queue.isEmpty()) {
    existingReturn.OwnerId = queue[0].Id;
}
insert existingReturn;

for (Shop_Order__c s : [SELECT Name, Order_Number__c, Item__c, Delivered_Date__c, Status__c, Contact__r.Email FROM Shop_Order__c WHERE Id IN :shipments ORDER BY Name]) {
    System.debug('ASCEND ' + s.Name + ' | ' + s.Order_Number__c + ' | ' + s.Item__c + ' | ' + s.Delivered_Date__c + ' | ' + s.Status__c + ' | ' + s.Contact__r.Email);
}
System.debug('ASCEND existing return case ' + [SELECT CaseNumber FROM Case WHERE Id = :existingReturn.Id].CaseNumber);
